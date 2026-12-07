"""Regresión sintética del crédito automático y la proyección vigente."""
from pathlib import Path
import sys

import psycopg

folder = Path(__file__).resolve().parent
with psycopg.connect(host="127.0.0.1", port=int(sys.argv[1]), dbname="swl_ponche_isolated",
                     user="postgres", autocommit=True) as db:
    assert db.execute("SHOW server_version_num").fetchone()[0] == "170011"
    db.execute("""
      CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
      CREATE SCHEMA auth; CREATE SCHEMA swl_private;
      CREATE TABLE public.swl_live_games(id int PRIMARY KEY, home_team_id int, away_team_id int,
        is_top bool, version bigint, status text, home_manager_id uuid, away_manager_id uuid);
      CREATE TABLE public.swl_game_lineups(game_id int, team_id int, defensive_positions jsonb);
      CREATE TABLE public.swl_game_events(id bigint PRIMARY KEY, game_id int, is_top bool,
        event_type text, event_data jsonb, version bigint);
      CREATE TABLE swl_private.v59_fielding_event(event_id bigint PRIMARY KEY REFERENCES swl_game_events(id), credits jsonb);
      CREATE TABLE swl_private.player_identity(account_id uuid, player_id uuid);
      CREATE TABLE swl_private.v59_public_player(player_id uuid, listed bool);
      CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql AS $$ SELECT '10000000-0000-4000-8000-000000000001'::uuid $$;
      INSERT INTO swl_live_games VALUES (1,10,20,false,8,'IN_PROGRESS',auth.uid(),NULL);
      INSERT INTO swl_game_lineups VALUES
        (1,10,'{"10000000-0000-4000-8000-000000000010":"C"}'),
        (1,20,'{"10000000-0000-4000-8000-000000000020":"C"}');
    """, prepare=False)
    db.execute((folder / "instalacion.sql").read_text(), prepare=False)
    db.execute("""
      INSERT INTO swl_game_events VALUES
        (1,1,true,'STRIKE','{"plate_appearance_completed":false}',1),
        (2,1,true,'STRIKE','{"plate_appearance_completed":true}',2),
        (3,1,false,'STRIKE','{"plate_appearance_completed":true}',3),
        (4,1,true,'FOUL','{"plate_appearance_completed":true}',4);
    """, prepare=False)
    rows = db.execute("""SELECT event_id,credits->0->>'player_id',
       credits->0->>'putouts' FROM swl_private.v59_fielding_event ORDER BY event_id""").fetchall()
    assert rows == [(2,"10000000-0000-4000-8000-000000000010","1"),
                    (3,"10000000-0000-4000-8000-000000000020","1")]
    db.execute("UPDATE swl_game_lineups SET defensive_positions='{}' WHERE team_id=10")
    db.execute("""INSERT INTO swl_game_events VALUES
       (5,1,true,'STRIKE','{"plate_appearance_completed":true}',5),
       (6,1,false,'UNDO_OUT','{"reverts_version":3}',6)""")
    source = (folder.parent / "54_v59_privada/SWL-V59-candidato-LAB.sql").read_text()
    start = source.index("CREATE FUNCTION swl_private.v59_visible_fielding")
    end = source.index("CREATE FUNCTION public.swl_v59_event_fielding", start)
    # The actual projection uses a UUID game ID. This fixture uses integer IDs.
    db.execute(source[start:end].replace("p_game_id uuid","p_game_id int").replace("(bigint,uuid)","(bigint,int)"), prepare=False)
    assert db.execute("SELECT swl_private.v59_visible_fielding(3,1)").fetchone()[0] == []
    assert len(db.execute("SELECT swl_private.v59_visible_fielding(2,1)").fetchone()[0]) == 1
    assert not db.execute("""SELECT has_function_privilege('authenticated',
        'swl_private.v59_credit_catcher_on_strikeout()','EXECUTE')""").fetchone()[0]
    db.execute((folder / "reversion.sql").read_text(), prepare=False)
    db.execute("""INSERT INTO swl_game_events VALUES
       (7,1,false,'STRIKE','{"plate_appearance_completed":true}',7)""")
    assert db.execute("SELECT count(*) FROM swl_private.v59_fielding_event").fetchone()[0] == 2
    print("OK: ponche, cambio de mitad, receptor ausente, reversión y ACL")
