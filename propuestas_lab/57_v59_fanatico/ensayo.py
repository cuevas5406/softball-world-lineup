"""Run in a fresh PostgreSQL 17 instance on loopback, with logical WAL."""
import importlib.util
from pathlib import Path

from psycopg import sql

folder = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location(
    "swl_base_fan", folder.parent / "55_v59_deshacer_cancelacion" / "ensayo.py"
)
base = importlib.util.module_from_spec(spec)
spec.loader.exec_module(base)

def snapshot(conn, tables):
    data = {}
    for schema, name in tables:
        data[schema, name] = conn.execute(sql.SQL("""
          SELECT count(*), md5(coalesce(string_agg(h,'' ORDER BY h),''))
          FROM (SELECT md5(to_jsonb(r)::text) AS h FROM {} r) hashes
        """).format(sql.Identifier(schema, name))).fetchone()
    sequences = conn.execute("""
      SELECT * FROM pg_sequences WHERE schemaname IN ('auth','public','swl_private')
      ORDER BY schemaname,sequencename
    """).fetchall()
    functions = conn.execute("""
      SELECT n.nspname,p.proname,p.oid,p.proowner,p.proacl,p.prosecdef,p.proconfig,md5(p.prosrc)
      FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
      WHERE n.nspname IN ('public','swl_private')
        AND p.proname NOT IN (
          'swl_v59_public_players','swl_v59_public_player_stats_page','swl_v59_spectator_box_source',
          'v59_fan_can_list','v59_fan_game_changed','swl_v59_fan_players',
          'swl_v59_fan_team_search','swl_v59_fan_my_visibility','swl_v59_fan_game'
        )
      ORDER BY p.oid
    """).fetchall()
    return data, sequences, functions


with base.connect() as conn:
    base.setup(conn)
    parent = folder.parent
    conn.execute((parent / "55_v59_deshacer_cancelacion" /
                  "SWL-V59-Deshacer-DP-cancelacion-transaccion-LAB.sql").read_text(), prepare=False)
    conn.execute("""
      ALTER TABLE auth.users ADD COLUMN email text, ADD COLUMN email_confirmed_at timestamptz;
      CREATE TABLE swl_private.player_invitation(account_id uuid PRIMARY KEY, player_id uuid UNIQUE, expires_at timestamptz);
      CREATE TABLE swl_private.player_link_audit(action text,actor uuid,account_id uuid,player_id uuid,team_id uuid);
    """)
    conn.execute((parent / "12_posiciones_del_pelotero.sql").read_text(), prepare=False)
    issuer_source = (parent / "48_vinculacion_v58" / "SWL-Vinculacion-V58-LAB.sql").read_text()
    issuer = issuer_source[issuer_source.index("CREATE FUNCTION swl_private.v58_check_link_issuer"):
                           issuer_source.index("CREATE FUNCTION public.swl_v58_player_invitation")]
    conn.execute(issuer, prepare=False)
    conn.execute((parent / "56_v59_peloteros" /
                  "SWL-V59-peloteros-transaccion-LAB.sql").read_text(), prepare=False)
    conn.execute("CREATE PUBLICATION supabase_realtime")
    conn.execute("ALTER TABLE public.teams ADD COLUMN team_code text")
    tables = conn.execute("""
      SELECT schemaname,tablename FROM pg_tables
      WHERE schemaname IN ('auth','public','swl_private')
      ORDER BY schemaname,tablename
    """).fetchall()
    before = snapshot(conn, tables)
    conn.execute((folder / "SWL-V59-fanatico-transaccion-LAB.sql").read_text(), prepare=False)
    assert snapshot(conn, tables) == before
    print("OK instalación sin cambios en tablas previas, secuencias ni funciones ajenas")
    conn.execute((folder / "regresion.sql").read_text(), prepare=False)
    print("OK proyección de Fanático, permisos, privacidad, buscador y señal de Realtime")
    proposal = parent / "61_pf_busqueda"
    conn.execute((proposal / "instalacion.sql").read_text(), prepare=False)
    conn.execute("SELECT set_config('request.jwt.claim.sub',%s,false)", (base.manager,))
    conn.execute("UPDATE public.teams SET name='Los 300' WHERE id=%s", (base.away,))
    for term in ("300", "Los 300", "lós 300", "LOS 300"):
        assert conn.execute("SELECT name FROM public.swl_v59_fan_team_search(%s)", (term,)).fetchall() == [("Los 300",)]
    conn.execute("UPDATE public.teams SET name='Los Jodones' WHERE id=%s", ("10000000-0000-0000-0000-000000000001",))
    for term in ("Jodones", "Jodo", "JÓDO"):
        assert conn.execute("SELECT name FROM public.swl_v59_fan_team_search(%s)", (term,)).fetchall() == [("Los Jodones",)]
    assert {row[0] for row in conn.execute("SELECT name FROM public.swl_v59_fan_team_search('Los')")} == {"Los 300", "Los Jodones"}
    conn.execute("UPDATE public.players SET universal_id='SWL-0033' WHERE first_name='Martina'")
    for term in ("0033", "SWL-0033", "martína", "rivera", "Los Jodones"):
        assert conn.execute("SELECT code FROM public.swl_v59_fan_players(%s)", (term,)).fetchall() == [("SWL-0033",)]
    assert conn.execute("SELECT name FROM public.swl_v59_fan_team_search('no coincide')").fetchall() == []
    conn.execute((proposal / "reversion.sql").read_text(), prepare=False)
    print("OK PF-16: nombre numérico, coincidencia exacta, acentos y reversión")
    publication = parent / "63_pf_visibilidad"
    conn.execute((publication / "instalacion.sql").read_text(), prepare=False)
    conn.execute("ALTER TABLE public.rosters ADD COLUMN is_refuerzo boolean DEFAULT false")
    player = "30000000-0000-0000-0000-000000000003"
    home = "10000000-0000-0000-0000-000000000001"
    conn.execute("""INSERT INTO public.rosters(team_id,player_id,is_refuerzo)
      SELECT %s,%s,false WHERE NOT EXISTS(SELECT FROM public.rosters WHERE team_id=%s AND player_id=%s)""",
      (home, player, home, player))
    conn.execute("INSERT INTO public.team_admins(team_id,user_id,active) VALUES (%s,%s,true)", (home, base.manager))
    conn.execute("SELECT set_config('request.jwt.claim.sub',%s,false)", (base.manager,))
    call = "SELECT public.swl_pf_publication(%s,%s,%s,%s,%s,'AUT-ABCDEFGH')"
    assert conn.execute(call, ("status", player, home, False, False)).fetchone()[0] == "pending"
    assert conn.execute("SELECT count(*) FROM public.swl_v59_fan_players(p_player_id=>%s)", (player,)).fetchone()[0] == 0
    conn.execute("SET ROLE authenticated")
    conn.execute("SELECT set_config('request.jwt.claim.sub',%s,false)",
                 ("20000000-0000-0000-0000-000000000099",))
    try:
        conn.execute(call, ("authorize", player, home, True, True))
        raise AssertionError("An unrelated account authorized the profile")
    except base.psycopg.errors.InsufficientPrivilege:
        pass
    conn.execute("SELECT set_config('request.jwt.claim.sub',%s,false)", (base.manager,))
    assert conn.execute(call, ("authorize", player, home, True, True)).fetchone()[0] == "public"
    assert conn.execute("SELECT count(*) FROM public.swl_v59_fan_players(p_player_id=>%s)", (player,)).fetchone()[0] == 1
    assert conn.execute(call, ("withdraw", player, home, False, False)).fetchone()[0] == "withdrawn"
    assert conn.execute("SELECT count(*) FROM public.swl_v59_fan_players(p_player_id=>%s)", (player,)).fetchone()[0] == 0
    conn.execute("RESET ROLE")
    conn.execute((publication / "reversion.sql").read_text(), prepare=False)
    assert conn.execute("SELECT count(*) FROM swl_private.pf_publication_audit").fetchone()[0] == 2
    print("OK PF-11: autorización desde roster, proyección y retiro sin borrar auditoría")
    conn.execute((folder / "SWL-V59-fanatico-reversion-LAB.sql").read_text(), prepare=False)
    assert conn.execute("""
      SELECT to_regprocedure('public.swl_v59_fan_game(uuid)') IS NULL
        AND to_regclass('public.swl_v59_fan_game_updates') IS NULL
        AND EXISTS (SELECT FROM swl_private.v59_fan_adult_authorization
          WHERE approved_photo_url='https://cdn.example.invalid/swl/deportiva.jpg')
    """).fetchone()[0]
    print("OK reversión verificada; se conservó la acreditación privada")
