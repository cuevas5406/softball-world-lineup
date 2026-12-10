"""PF-20 / PF-19, PostgreSQL desechable en loopback."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import json
from threading import Barrier
import sys

import psycopg

root = Path(__file__).resolve().parent
base = root.parent / '75_pf_backoffice'
port = int(sys.argv[1])


def connect():
    return psycopg.connect(host='127.0.0.1', port=port, dbname='swl_players_isolated',
                           user='postgres', autocommit=True)


def uid(index):
    return f'10000000-0000-4000-8000-{index:012d}'


def as_user(db, actor, aal='aal2'):
    db.execute('RESET ROLE')
    db.execute("SELECT set_config('request.jwt.claim.sub', %s, false)", (actor,))
    db.execute("SELECT set_config('request.jwt.claims', %s, false)",
               (json.dumps(
                   {'aal': aal, 'session_id': sessions[actor]}),))
    db.execute('SET ROLE authenticated')


def denied(operation, code):
    try:
        operation()
    except psycopg.Error as error:
        assert error.sqlstate == code, error
    else:
        raise AssertionError('Acceso o transición no autorizada')


def act(db, challenge, revision, action, confirmation=None):
    return db.execute('SELECT swl_pf_backoffice_archive_act(%s,%s,%s,%s)',
                      (challenge, revision, action, confirmation or challenge)).fetchone()[0]


operator, approver, other = map(uid, range(1, 4))
sessions = {actor: uid(index) for index, actor in enumerate((operator, approver, other), 11)}
home, away, protected = map(uid, range(41, 44))
start = Barrier(2)


def confirm(challenge):
    with connect() as db:
        as_user(db, approver)
        start.wait(timeout=5)
        try:
            return act(db, challenge, 1, 'approve')['state']
        except psycopg.Error as error:
            return error.sqlstate


with connect() as db:
    # Reuse the installation fixture of 75, excluding its own exercise and rollback.
    fixture = (base / 'ensayo.py').read_text().split('    def uid(n):', 1)[0]
    exec(compile(fixture, str(base / 'ensayo.py'), 'exec'), {
        '__file__': str(base / 'ensayo.py'),
    })
    db.execute((root.parent / '74_pf_cancelacion_confirmada/candidata.sql').read_text(), prepare=False)
    db.execute((root / 'instalacion.sql').read_text(), prepare=False)
    for actor, session in sessions.items():
        db.execute('INSERT INTO auth.users(id) VALUES (%s)', (actor,))
        db.execute('INSERT INTO auth.sessions VALUES (%s,%s,NULL)', (session, actor))
    db.execute('INSERT INTO swl_private.pf_challenge_archive_operator VALUES (%s),(%s)', (operator,approver))
    db.execute('INSERT INTO public.teams VALUES (%s,%s),(%s,%s)', (home,other,away,operator))
    db.execute("INSERT INTO team_admins VALUES (%s,%s,'active')", (home,other))
    db.execute("INSERT INTO public.swl_live_games VALUES (%s,'OFFICIAL')", (protected,))
    challenge, linked, accepted = [
        db.execute("""INSERT INTO public.swl_v56_challenges
            (home_team_id,away_team_id,scheduled_at,status,game_id)
            VALUES(%s,%s,now(),%s,%s) RETURNING id""", (home,away,status,game)).fetchone()[0]
        for status, game in [('CANCELLED', None), ('CANCELLED', protected), ('ACCEPTED', None)]
    ]

    as_user(db, operator, 'aal1')
    denied(lambda: act(db, challenge, 0, 'request'), '42501')
    as_user(db, other)
    denied(lambda: act(db, challenge, 0, 'request'), '42501')
    as_user(db, operator)
    assert db.execute('SELECT swl_pf_backoffice_capabilities()').fetchone()[0]['archive']
    denied(lambda: act(db, challenge, 0, 'request', linked), '22023')
    denied(lambda: act(db, linked, 0, 'request'), '55000')
    denied(lambda: act(db, accepted, 0, 'request'), '55000')
    assert act(db, challenge, 0, 'request')['state'] == 'REQUESTED'
    denied(lambda: act(db, challenge, 1, 'approve'), '42501')
    with ThreadPoolExecutor(2) as pool:
        results = list(pool.map(confirm, [challenge, challenge]))
    assert sorted(results) == ['40001', 'ARCHIVED']

    as_user(db, other)
    assert db.execute('SELECT swl_pf_archived_agenda_ids(%s,%s)', (home,[challenge])).fetchall() == [(challenge,)]
    assert not db.execute('SELECT swl_pf_archived_agenda_ids(%s,%s)', (away,[challenge])).fetchall()
    denied(lambda: db.execute('SELECT * FROM swl_private.pf_challenge_archive'), '42501')
    as_user(db, approver)
    assert act(db, challenge, 2, 'restore')['state'] == 'RESTORED'
    history = db.execute('SELECT swl_pf_backoffice_archive_read(%s)', (challenge,)).fetchone()[0]['history']
    assert [entry['action'] for entry in history] == [
        'challenge_archive_restore', 'challenge_archive_approve', 'challenge_archive_request']
    assert all(set(entry) == {'action','at'} for entry in history)
    as_user(db, other)
    assert not db.execute('SELECT swl_pf_archived_agenda_ids(%s,%s)', (home,[challenge])).fetchall()

    db.execute('RESET ROLE')
    db.execute('DELETE FROM auth.sessions WHERE id=%s', (sessions[approver],))
    as_user(db, approver)
    denied(lambda: act(db, challenge, 3, 'request'), '42501')
    db.execute('RESET ROLE')
    db.execute((root / 'reversion.sql').read_text(), prepare=False)
    assert db.execute('SELECT count(*) FROM swl_private.pf_backoffice_audit').fetchone()[0] == 3
    assert db.execute('SELECT count(*) FROM public.swl_v56_challenges').fetchone()[0] == 3
    assert db.execute('SELECT status FROM public.swl_live_games WHERE id=%s', (protected,)).fetchone()[0] == 'OFFICIAL'
    assert db.execute("SELECT to_regprocedure('public.swl_pf_archived_agenda_ids(uuid,uuid[])')").fetchone()[0] is None
    assert set(db.execute('SELECT swl_pf_backoffice_capabilities()').fetchone()[0]) == {'sponsors','stadiums'}

print('PF20_ADMIN_ARCHIVE_VERIFIED')
