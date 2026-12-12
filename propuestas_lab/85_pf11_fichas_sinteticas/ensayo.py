"""PF-11 synthetic visibility only, on the disposable PostgreSQL 17.11 fixture."""
import importlib.util
import re
from pathlib import Path

folder = Path(__file__).resolve().parent
parent = folder.parent
spec = importlib.util.spec_from_file_location("base", parent / "55_v59_deshacer_cancelacion/ensayo.py")
base = importlib.util.module_from_spec(spec)
spec.loader.exec_module(base)

with base.connect() as conn:
    assert conn.execute("SHOW server_version_num").fetchone()[0] == "170011"
    base.setup(conn)
    conn.execute((Path(spec.origin).parent /
                  "SWL-V59-Deshacer-DP-cancelacion-transaccion-LAB.sql").read_text())
    conn.execute("""
      ALTER TABLE auth.users ADD COLUMN email text, ADD COLUMN email_confirmed_at timestamptz;
      CREATE TABLE swl_private.player_invitation(account_id uuid PRIMARY KEY, player_id uuid UNIQUE, expires_at timestamptz);
      CREATE TABLE swl_private.player_link_audit(action text,actor uuid,account_id uuid,player_id uuid,team_id uuid);
    """)
    conn.execute((parent / "12_posiciones_del_pelotero.sql").read_text())
    issuer = (parent / "48_vinculacion_v58/SWL-Vinculacion-V58-LAB.sql").read_text()
    conn.execute(issuer[issuer.index("CREATE FUNCTION swl_private.v58_check_link_issuer"):
                        issuer.index("CREATE FUNCTION public.swl_v58_player_invitation")])
    conn.execute((parent / "56_v59_peloteros/SWL-V59-peloteros-transaccion-LAB.sql").read_text())
    conn.execute("CREATE PUBLICATION supabase_realtime")
    conn.execute("ALTER TABLE public.teams ADD COLUMN team_code text")
    conn.execute((parent / "57_v59_fanatico/SWL-V59-fanatico-transaccion-LAB.sql").read_text())

    conn.execute((parent / "61_pf_busqueda/instalacion.sql").read_text())
    conn.execute((parent / "84_pf11_historial/instalacion.sql").read_text())
    conn.execute("""
      CREATE FUNCTION public.swl_push_dispatch_tick() RETURNS text LANGUAGE sql AS $$
        SELECT 'https://wgeziptdoabyicufnrfk.supabase.co/functions/v1/swl-fcm-dispatch'::text
      $$;
      TRUNCATE public.players CASCADE;
      ALTER TABLE public.swl_game_lineups DISABLE TRIGGER USER;
    """)
    install = (folder / "instalacion.sql").read_text()
    players = re.findall(r"\('([0-9a-f-]{36})','(SWL-[A-Z0-9]+)'\)", install)
    assert len(players) == 34
    for index, (player, code) in enumerate(players):
        conn.execute("INSERT INTO public.players(id,universal_id,first_name,last_name,photo_url) VALUES (%s,%s,%s,'Fixture','https://private.invalid/photo')",
                     (player, code, f"Sintético {index}"))
    batter, pitcher, runner, history = [p[0] for p in players[:4]]
    conn.execute("UPDATE public.swl_game_lineups SET lineup=jsonb_build_array(jsonb_build_object('player_id',%s::text,'order',1)) WHERE game_id=%s AND team_id=%s", (batter,base.game,base.away))
    conn.execute("UPDATE public.swl_game_lineups SET pitcher_id=%s WHERE game_id=%s AND team_id<>%s", (pitcher,base.game,base.away))
    conn.execute("ALTER TABLE public.swl_game_lineups ENABLE TRIGGER USER")
    conn.execute("UPDATE public.swl_live_games SET version=2,status='OFFICIAL' WHERE id=%s", (base.game,))
    conn.execute("INSERT INTO public.swl_v56_runner_identity(game_id,game_version,first_player_id) VALUES (%s,2,%s)", (base.game,runner))
    conn.execute("""
      INSERT INTO public.swl_game_events(game_id,version,actor_id,batting_team_id,inning,is_top,event_type,event_data)
      VALUES (%s,2,%s,%s,1,true,'HIT',jsonb_build_object(
        'batter_id',%s::text,'pitcher_id',%s::text,'player_id',%s::text,
        'runner_id',%s::text,'email','sentinel@example.invalid','batter_base',1))
    """, (base.game,base.manager,base.away,batter,pitcher,history,runner))
    conn.execute(install)
    outsider = "10000000-0000-4000-8000-000000000099"
    conn.execute("INSERT INTO public.players(id,universal_id,first_name) VALUES (%s,'SWL-NEW','Sin acreditar')", (outsider,))
    conn.execute("SELECT set_config('request.jwt.claim.sub',%s,false)", (base.outsider,))
    assert not conn.execute("SELECT has_table_privilege('authenticated','swl_private.pf_lab_synthetic_player','SELECT')").fetchone()[0]
    conn.execute("SET ROLE authenticated")
    assert conn.execute("SELECT count(*) FROM public.swl_v59_fan_players(p_limit=>50) p WHERE p.photo_url IS NULL AND p.id<>%s", (outsider,)).fetchone()[0] == 0
    for player, _ in players:
        assert conn.execute("SELECT count(*) FROM public.swl_v59_fan_players(p_player_id=>%s) WHERE photo_url IS NULL", (player,)).fetchone()[0] == 1
    assert conn.execute("SELECT count(*) FROM public.swl_v59_fan_players(p_player_id=>%s)", (outsider,)).fetchone()[0] == 0
    projection = conn.execute("SELECT public.swl_v59_fan_game(%s)", (base.game,)).fetchone()[0]
    names = {r["id"]:r["first_name"] for r in projection["players"]}
    assert all(names.get(pid) for pid in (batter,pitcher,runner,history))
    assert projection["runners"][0] == runner
    assert "sentinel@example.invalid" not in str(projection)
    assert "private.invalid" not in str(projection)
    stats = conn.execute("SELECT public.swl_v59_public_player_stats_page(%s)", (batter,)).fetchone()[0]
    assert any(row["game"]["id"] == base.game for row in stats["games"])
    conn.execute("RESET ROLE")
    conn.execute("INSERT INTO swl_private.v59_public_player(player_id,listed) VALUES (%s,false)", (batter,))
    conn.execute("INSERT INTO swl_private.v59_fan_adult_authorization(player_id,evidence_ref,revoked_at) VALUES (%s,'revocada-fixture',now())", (history,))
    conn.execute("SET ROLE authenticated")
    for player in (batter, history):
        assert conn.execute("SELECT count(*) FROM public.swl_v59_fan_players(p_player_id=>%s)", (player,)).fetchone()[0] == 0
    conn.execute("RESET ROLE")
    directory = parent / "86_pf11_directorio"
    conn.execute((directory / "instalacion.sql").read_text())
    conn.execute("SET ROLE authenticated")
    page1 = conn.execute("SELECT id, photo_url FROM public.swl_v59_fan_players('')").fetchall()
    page2 = conn.execute("SELECT id, photo_url FROM public.swl_v59_fan_players('',p_offset=>25)").fetchall()
    assert len(page1) == 25 and len(page2) == 7
    assert len(set(page1 + page2)) == 32
    assert all(photo is None and str(pid) not in (outsider,batter,history) for pid,photo in page1 + page2)
    assert conn.execute("SELECT count(*) FROM public.swl_v59_fan_players()").fetchone()[0] == 0
    assert conn.execute("SELECT count(*) FROM public.swl_v59_fan_players('s')").fetchone()[0] == 0
    conn.execute("SELECT set_config('request.jwt.claim.sub','',false)")
    assert conn.execute("SELECT count(*) FROM public.swl_v59_fan_players('')").fetchone()[0] == 0
    conn.execute("RESET ROLE")
    conn.execute((directory / "reversion.sql").read_text())
    conn.execute("SELECT set_config('request.jwt.claim.sub',%s,false)", (base.outsider,))
    conn.execute("SET ROLE authenticated")
    assert conn.execute("SELECT count(*) FROM public.swl_v59_fan_players('')").fetchone()[0] == 0
    conn.execute("RESET ROLE")
    print("OK PF-86: dos páginas, elegibilidad, anonimato y reversión")
    conn.execute((folder / "reversion.sql").read_text())
    assert conn.execute("SELECT count(*) FROM public.players").fetchone()[0] == 35
    assert conn.execute("SELECT count(*) FROM swl_private.v59_fan_adult_authorization").fetchone()[0] == 1
    print("OK PF-11: 34 fichas, pizarra, historial, alineaciones, corredores, estadísticas, reserva y reversión")
