"""Build the isolated PostgreSQL 17 test input, without running SQL."""
from hashlib import md5
from pathlib import Path
import json
import re
import sys

folder = Path(__file__).resolve().parent
previous = folder.parent / "53_v59"
baseline = (folder.parent / "45_auditoria_cl" / "SWL-Carreras-Limpias-transaccion-LAB.sql").read_text(encoding="utf-8")
start = baseline.index("CREATE OR REPLACE FUNCTION public.swl_v57_spectator_box_source")
end = baseline.index("$source$;", start) + len("$source$;")
def trigger_block(path, function, trigger):
    source = (folder.parent / path).read_text(encoding="utf-8")
    start = source.index("CREATE FUNCTION " + function)
    end = source.index(";", source.index("EXECUTE FUNCTION " + trigger + "()", start))
    return source[start:end + 1]


participation = (folder.parent / "31_sustituciones_lab" / "migracion_y_pruebas.sql").read_text(encoding="utf-8")
participation = participation[participation.index("CREATE TABLE swl_private.v57_participation_gate"):
                              participation.index("create function public.swl_v56_change_pitcher")]

guards = [
    trigger_block("39_estabilizacion/SWL-Estabilizacion-transaccion-LAB.sql",
                  "swl_private.v57_guard_knockout_pending", "swl_private.v57_guard_knockout_pending"),
    trigger_block("50_roles_v58/SWL-Roles-y-Codigos-transaccion-LAB.sql",
                  "swl_private.v58_guard_game_manager", "swl_private.v58_guard_game_manager"),
]
backup = json.loads((folder.parent / "32_cancelacion_lab" / "respaldo_previo_lab.json").read_text(encoding="utf-8"))["previous_schema"]
turn_lock = backup["related"]["swl_v56_lock_batting_turn(uuid,bigint)"]
if md5(turn_lock.split("$function$")[1].encode()).hexdigest() != "c6a5b4bb6b71194fe235c479bf274144":
    raise ValueError("La definición del bloqueo de turno no coincide con la huella de LAB.")
runner = next(t for t in backup["triggers"] if "swl_v56_sync_runner_identity_trigger" in t["trigger"])

def versioned_function(relative, name, expected_md5=None):
    source = (folder.parent / relative).read_text(encoding="utf-8")
    pattern = r"(?is)create\s+(?:or\s+replace\s+)?function\s+public\." + name + r"\s*\([^$]*?\bas\s*(\$\w*\$)(.*?)\1\s*;"
    match = re.search(pattern, source)
    if match is None or (expected_md5 and md5(match[2].encode()).hexdigest() != expected_md5):
        raise ValueError("Missing versioned definition for " + name)
    return match[0]


regression = (folder / "regresion.sql").read_text(encoding="utf-8")
declarations = regression.split("DECLARE\n", 1)[1].split("BEGIN\n", 1)[0]
seed_rows = regression.split("  INSERT INTO auth.users", 1)[1].split("  PERFORM set_config", 1)[0]
lab_functions = (folder / "motor_lab.sql").read_text(encoding="utf-8")
lab_fingerprints = re.findall(
    r"^-- LAB PostgreSQL 17\.11 \| ([a-z0-9_.]+\([^)]*\)) \| md5\(prosrc\) ([0-9a-f]{32})$",
    lab_functions, re.MULTILINE)
lab_checks = "\n".join(
    f"IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('{signature}')) "
    f"IS DISTINCT FROM '{digest}' THEN RAISE EXCEPTION 'Huella distinta: {signature}'; END IF;"
    for signature, digest in lab_fingerprints
)
real_error = [
    "SAVEPOINT swl_versioned_error;",
    "ALTER TABLE public.swl_live_games ADD COLUMN outs integer DEFAULT 0, ADD COLUMN balls integer DEFAULT 0, ADD COLUMN strikes integer DEFAULT 0, ADD COLUMN swl_base_players uuid[], ADD COLUMN swl_ghost_player uuid, ADD COLUMN updated_at timestamptz, ADD COLUMN swl_super_margin integer DEFAULT 15, ADD COLUMN swl_knockout_margin integer DEFAULT 10, ADD COLUMN swl_knockout_mode text DEFAULT 'AUTO', ADD COLUMN swl_knockout_waived_through integer DEFAULT 0, ADD COLUMN swl_finish_requested_by uuid, ADD COLUMN swl_final_half_completed boolean;",
    "ALTER TABLE public.swl_v56_pitching_events ADD COLUMN pitch_count integer, ADD COLUMN pitch_balls integer, ADD COLUMN pitch_strikes integer, ADD COLUMN pitch_in_play integer;",
    "CREATE TABLE public.swl_v56_match_decisions(game_id uuid, version bigint, action text, actor_id uuid);",
    "CREATE TABLE public.swl_game_batting_turns(game_id uuid, team_id uuid, next_order integer, updated_at timestamptz, PRIMARY KEY (game_id,team_id));",
    "DROP FUNCTION public.swl_v57_defensive_error(uuid,bigint,text,uuid,jsonb);",
    versioned_function("39_estabilizacion/error_defensivo_propuesta.sql", "swl_v57_defensive_error", "e8ee368c3b21de14999e13b0168fda26"),
    versioned_function("09_jugadas_especiales.sql", "swl_v56_base_occupancy"),
    "ALTER TABLE public.swl_game_lineups ADD COLUMN revision bigint DEFAULT 0, ADD COLUMN updated_at timestamptz, ADD COLUMN submitted_by uuid, ADD COLUMN pitcher_bats boolean DEFAULT false;",
    "ALTER TABLE public.swl_live_games ADD COLUMN swl_allow_roster_ghost boolean DEFAULT false, ADD COLUMN swl_home_signed boolean DEFAULT false, ADD COLUMN swl_away_signed boolean DEFAULT false;",
    "CREATE TABLE swl_private.v57_dp_undo_state(game_id uuid REFERENCES public.swl_live_games(id) ON DELETE CASCADE, version bigint, prior jsonb NOT NULL CHECK (jsonb_typeof(prior)='object'), cursor_before integer, runner_identity jsonb, snapshot_schema smallint NOT NULL CHECK (snapshot_schema IN (1,2)), PRIMARY KEY(game_id,version));",
    "ALTER TABLE swl_private.v57_dp_undo_state ENABLE ROW LEVEL SECURITY;",
    "ALTER TABLE public.team_admins ADD COLUMN status text DEFAULT 'active', ADD COLUMN revoked_at timestamptz;",
    "ALTER TABLE public.team_managers ADD COLUMN status text DEFAULT 'active', ADD COLUMN starts_at timestamptz DEFAULT now(), ADD COLUMN expires_at timestamptz;",
    "CREATE TABLE public.rosters(id uuid PRIMARY KEY DEFAULT gen_random_uuid(), team_id uuid NOT NULL REFERENCES public.teams(id), player_id uuid NOT NULL REFERENCES public.players(id), removed_at timestamptz);",
    "ALTER TABLE public.swl_v56_pitcher_changes ADD COLUMN innings_number integer, ADD COLUMN actor_id uuid, ADD COLUMN created_at timestamptz DEFAULT now();",
    "DROP FUNCTION public.swl_v57_double_play(uuid,bigint,integer);",
    "DROP FUNCTION public.swl_v57_double_play_advanced(uuid,bigint,integer,jsonb,text);",
    "DROP FUNCTION public.swl_v57_batted_ball(uuid,bigint,text,uuid,jsonb);",
    lab_functions,
    f"DO $hashes$ BEGIN {lab_checks} END; $hashes$;",
    "DO $seed$\nDECLARE\n" + declarations + "BEGIN\n  INSERT INTO auth.users" + seed_rows + "END;\n$seed$;",
    "SAVEPOINT swl_real_runner;",
    "DROP TABLE public.swl_v56_runner_identity;",
    """CREATE TABLE public.swl_v56_runner_identity(
      game_id uuid PRIMARY KEY REFERENCES public.swl_live_games(id) ON DELETE CASCADE,
      game_version bigint NOT NULL CHECK (game_version>=0),
      first_player_id uuid, second_player_id uuid, third_player_id uuid,
      updated_at timestamptz NOT NULL DEFAULT now(),
      CHECK ((first_player_id IS NULL OR second_player_id IS NULL OR first_player_id<>second_player_id)
        AND (first_player_id IS NULL OR third_player_id IS NULL OR first_player_id<>third_player_id)
        AND (second_player_id IS NULL OR third_player_id IS NULL OR second_player_id<>third_player_id)));""",
    "ALTER TABLE public.swl_v56_runner_identity ENABLE ROW LEVEL SECURITY;",
    (folder / "corredores_real.sql").read_text(encoding="utf-8"),
    "ROLLBACK TO SAVEPOINT swl_real_runner;",
    "SAVEPOINT swl_real_batted;",
    (folder / "batazo_dp_real.sql").read_text(encoding="utf-8"),
    "ROLLBACK TO SAVEPOINT swl_real_batted;",
    (folder / "cierre_por_jugada.sql").read_text(encoding="utf-8"),
    (folder / "error_real.sql").read_text(encoding="utf-8"),
    "ROLLBACK TO SAVEPOINT swl_versioned_error;",
]
candidate = (folder / "SWL-V59-candidato-LAB.sql").read_text(encoding="utf-8").rstrip()
if not candidate.endswith("COMMIT;"):
    raise ValueError("Expected one final COMMIT to replace by ROLLBACK.")
if sys.argv[1:] == ["--concurrencia"]:
    end = real_error.index("SAVEPOINT swl_real_runner;")
    sys.stdout.write("\n".join(real_error[1:end]) + "\n")
    raise SystemExit(0)
if sys.argv[1:]:
    raise SystemExit("Opción desconocida")
sys.stdout.write("\n".join([
    r"\set ON_ERROR_STOP on",
    "DO $$BEGIN IF current_setting('server_version_num')::integer / 10000 <> 17 THEN RAISE EXCEPTION 'Se requiere PostgreSQL 17'; END IF; END$$;",
    (folder / "fixture.sql").read_text(encoding="utf-8"),
    baseline[start:end],
    participation,
    *guards,
    turn_lock.rstrip() + ";",
    runner["function"].rstrip() + ";",
    runner["trigger"].rstrip() + ";",
    (folder / "historico_fixture.sql").read_text(encoding="utf-8"),
    (previous / "SWL-V59-integridad-antes.sql").read_text(encoding="utf-8"),
    candidate[:-len("COMMIT;")],
    "ALTER TABLE public.swl_game_events ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY;",
    regression,
    *real_error,
    """DO $history$ BEGIN
       IF NOT EXISTS (SELECT FROM public.swl_game_events WHERE id=910003 AND event_data='{"runs":1}')
         OR EXISTS (SELECT FROM swl_private.v59_fielding_event WHERE event_id=910003) THEN
         RAISE EXCEPTION 'Se alteró o completó indebidamente un evento histórico';
       END IF;
       END; $history$;""",
    "ROLLBACK;",
    (previous / "SWL-V59-integridad-despues.sql").read_text(encoding="utf-8").replace(
        "SELECT 'SWL_V59_ROLLBACK_VERIFIED';",
        """DO $$BEGIN
        IF to_regclass('swl_private.v59_fielding_event') IS NOT NULL
           OR to_regprocedure('public.swl_v59_event_fielding(uuid,bigint)') IS NOT NULL
           OR to_regprocedure('public.swl_v59_spectator_box_source(uuid)') IS NOT NULL
           OR to_regprocedure('swl_private.v59_visible_fielding(bigint,uuid)') IS NOT NULL
        THEN RAISE EXCEPTION 'Quedó un objeto privado tras rollback'; END IF;
        END$$;
        SELECT 'SWL_V59_PRIVATE_ROLLBACK_VERIFIED';""",
    ),
]) + "\n")
