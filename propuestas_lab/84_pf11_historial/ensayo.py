"""PF-11 only, on the disposable PostgreSQL 17.11 fixture."""
import importlib.util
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
    participants = dict(zip(("Bateador", "Lanzador", "Corredor", "Participante", "Reservado", "Retirado"),
                            (f"60000000-0000-4000-8000-{i:012d}" for i in range(1, 7))))
    for name, player in participants.items():
        conn.execute("INSERT INTO public.players(id,first_name,last_name) VALUES (%s,%s,'Sintético')",
                     (player, name))
        if name != "Reservado":
            conn.execute("INSERT INTO swl_private.v59_fan_adult_authorization(player_id,evidence_ref) VALUES (%s,'fixture')",
                         (player,))
    conn.execute("UPDATE swl_private.v59_fan_adult_authorization SET revoked_at=now() WHERE player_id=%s",
                 (participants["Retirado"],))
    conn.execute("UPDATE public.swl_live_games SET version=3 WHERE id=%s", (base.game,))
    conn.execute("""
      INSERT INTO public.swl_game_events(game_id,version,actor_id,batting_team_id,inning,is_top,event_type,event_data)
      VALUES (%s,2,%s,%s,1,true,'HIT',jsonb_build_object(
        'batter_id',%s::text,'pitcher_id',%s::text,'runner_id',%s::text,'player_id',%s::text,
        'scoring_player_ids',jsonb_build_array(%s::text,%s::text),'email','sentinel@example.invalid'))
    """, (base.game,base.manager,base.away,*participants.values()))

    def names():
        conn.execute("SELECT set_config('request.jwt.claim.sub',%s,false)", (base.outsider,))
        conn.execute("SET ROLE authenticated")
        try:
            result = conn.execute("SELECT public.swl_v59_fan_game(%s)", (base.game,)).fetchone()[0]
        finally:
            conn.execute("RESET ROLE")
        assert "sentinel@example.invalid" not in str(result)
        return {player["id"]: player["first_name"] for player in result["players"]}

    before = names()
    assert before[participants["Bateador"]] == "Bateador"
    assert before[participants["Corredor"]] == "Corredor"
    assert participants["Lanzador"] not in before and participants["Participante"] not in before
    conn.execute((folder / "instalacion.sql").read_text())
    after = names()
    for name in ("Bateador", "Lanzador", "Corredor", "Participante"):
        assert after[participants[name]] == name
    for name in ("Reservado", "Retirado"):
        assert after[participants[name]] is None
    conn.execute((folder / "reversion.sql").read_text())
    assert names() == before
    print("OK PF-11: nombres registrados, reserva y revocación, filtro privado, ACL y reversión")
