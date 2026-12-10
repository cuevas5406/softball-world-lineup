"""Tests the SQL contract on disposable PostgreSQL 17.11 with a transport double."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import sys

import psycopg

root = Path(__file__).resolve().parent


def connect():
    return psycopg.connect(host="127.0.0.1", port=int(sys.argv[1]),
                           dbname="swl_players_isolated", user="postgres", autocommit=True)


with connect() as db:
    assert db.info.server_version == 170011
    db.execute("""
        CREATE ROLE anon;
        CREATE ROLE authenticated;
        CREATE ROLE service_role;
        CREATE SCHEMA swl_private;
        CREATE SCHEMA net;
        CREATE TABLE swl_private.v59_notice_inbox (kind text NOT NULL);
        CREATE TABLE net.fixture_requests (url text, headers jsonb);
        CREATE FUNCTION net.http_post(url text, body jsonb DEFAULT '{}',
          params jsonb DEFAULT '{}', headers jsonb DEFAULT '{}', timeout_milliseconds integer DEFAULT 5000)
        RETURNS bigint LANGUAGE plpgsql AS $$
        BEGIN
          IF current_setting('swl.fixture_transport_down', true) = 'on' THEN
            RAISE EXCEPTION 'offline';
          END IF;
          INSERT INTO net.fixture_requests VALUES(url, headers);
          RETURN 1;
        END; $$;
    """)
    db.execute((root / "instalacion.sql").read_text(), prepare=False)
    db.execute("INSERT INTO swl_private.v59_notice_inbox VALUES ('REMINDER')")
    assert db.execute("SELECT count(*) FROM net.fixture_requests").fetchone()[0] == 0

    class RollbackFixture(Exception):
        pass

    try:
        with db.transaction():
            db.execute("INSERT INTO swl_private.v59_notice_inbox VALUES ('START')")
            assert db.execute("SELECT count(*) FROM net.fixture_requests").fetchone()[0] == 1
            raise RollbackFixture
    except RollbackFixture:
        pass
    assert db.execute("SELECT count(*) FROM net.fixture_requests").fetchone()[0] == 0

    with db.transaction():
        db.execute("INSERT INTO swl_private.v59_notice_inbox VALUES ('START'), ('FINAL')")
        db.execute("INSERT INTO swl_private.v59_notice_inbox VALUES ('OFFICIAL')")
    url, headers = db.execute("SELECT url, headers FROM net.fixture_requests").fetchone()
    assert url.endswith("/swl-fcm-dispatch?wake=1")
    token = db.execute("SELECT id FROM swl_private.v59_notice_wake").fetchone()[0]
    assert headers["authorization"] == f"Bearer {token}"
    assert db.execute("SELECT count(*) FROM net.fixture_requests").fetchone()[0] == 1
    assert not db.execute("""SELECT has_function_privilege('authenticated',
        'public.swl_v59_notice_redeem_wake(uuid)', 'EXECUTE')""").fetchone()[0]

    def redeem():
        with connect() as worker:
            worker.execute("SET ROLE service_role")
            return worker.execute("SELECT public.swl_v59_notice_redeem_wake(%s)", (token,)).fetchone()[0]

    with ThreadPoolExecutor(max_workers=2) as pool:
        assert sorted(pool.map(lambda _: redeem(), range(2))) == [False, True]

    db.execute("INSERT INTO swl_private.v59_notice_wake VALUES (%s, now() - interval '1 second')", (token,))
    assert not redeem()
    db.execute("SET swl.fixture_transport_down = 'on'")
    db.execute("INSERT INTO swl_private.v59_notice_inbox VALUES ('START')")
    assert db.execute("SELECT count(*) FROM swl_private.v59_notice_inbox").fetchone()[0] == 5
    db.execute((root / "reversion.sql").read_text(), prepare=False)
    assert db.execute("SELECT count(*) FROM swl_private.v59_notice_inbox").fetchone()[0] == 5

print("PF10_IMMEDIATE_WAKE_VERIFIED")
