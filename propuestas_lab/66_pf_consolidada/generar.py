"""Compose reviewed transactions without changing their bodies."""
from hashlib import sha256
from pathlib import Path

folder = Path(__file__).resolve().parent
order = [
    "60_pf_registro", "64_pf_invitacion", "63_pf_visibilidad",
    "65_pf_visibilidad_alta", "61_pf_busqueda", "62_pf_inicio",
]
existing = [
    "public.swl_v56_set_position_values(uuid,text,text)",
    "public.swl_v56_register_player_positions(uuid,text,text,text,text,text,text)",
    "public.swl_v59_fan_players(text,uuid,uuid,integer,integer)",
    "public.swl_v59_fan_team_search(text)",
    "swl_private.v59_notice_start_guard()",
    "swl_private.v59_notice_game()",
    "public.swl_v59_notice_tick()",
]
new = [
    "public.swl_pf_register_and_sign(uuid,uuid,text,text,text,text,text,text)",
    "public.swl_pf_link_request(text,text,uuid,uuid,uuid)",
    "public.swl_pf_publication(text,uuid,uuid,boolean,boolean,text)",
    "public.swl_pf_register_public_player(uuid,uuid,text,text,text,text,text,text,boolean,boolean,text)",
]
relations = [
    "public.players", "public.rosters", "public.swl_game_events",
    "public.swl_game_lineups", "public.swl_live_games", "public.swl_v56_challenges",
    "public.teams", "swl_private.player_identity",
    "swl_private.v59_fan_adult_authorization", "swl_private.v59_public_player",
    "swl_private.v59_notice_inbox", "swl_private.v59_notice_reminders",
]

def array(items, cast="text"):
    return "ARRAY[" + ",\n  ".join(f"'{item}'" for item in items) + f"]::{cast}[]"

snapshot = """
CREATE FUNCTION pg_temp.pf_snapshot() RETURNS jsonb
LANGUAGE plpgsql SET search_path='' AS $snapshot$
DECLARE rel text; digest text; result jsonb := '{}'::jsonb;
BEGIN
  FOREACH rel IN ARRAY TABLES LOOP
    EXECUTE format(
      'SELECT md5(count(*)::text || '':'' || coalesce(string_agg(h, '''' ORDER BY h), '''')) '
      'FROM (SELECT md5(to_jsonb(t)::text) h FROM %s t) hashed', rel::regclass
    ) INTO digest;
    result := result || jsonb_build_object(rel,digest);
  END LOOP;
  RETURN result || jsonb_build_object('sequences',(
      SELECT coalesce(jsonb_agg(to_jsonb(s) ORDER BY schemaname,sequencename),'[]')
      FROM pg_catalog.pg_sequences s WHERE schemaname IN ('public','swl_private')
    ));
END
$snapshot$;
""".replace("TABLES", array(relations + ["auth.users", "auth.identities"]))

policy = """
  IF has_function_privilege('anon','public.swl_v59_notice_tick()','EXECUTE')
    OR has_function_privilege('authenticated','public.swl_v59_notice_tick()','EXECUTE')
    OR NOT has_function_privilege('service_role','public.swl_v59_notice_tick()','EXECUTE')
  THEN RAISE EXCEPTION 'PF_CONSOLIDADA_ACL_TICK'; END IF;
"""

def guards(reverse):
    prior = "IS NULL" if reverse else "IS NOT NULL"
    target = "IS NOT NULL" if reverse else "IS NULL"
    return f"""
DO $pre$
DECLARE signature text;
BEGIN
  IF current_setting('server_version_num')::integer <> 170011 THEN
    RAISE EXCEPTION 'PF_CONSOLIDADA_VERSION: se requiere PostgreSQL 17.11';
  END IF;
  FOREACH signature IN ARRAY {array(existing + ['public.swl_sign_player(uuid,uuid,boolean)', 'public.swl_can_manage_roster(uuid)', 'swl_private.v59_fan_can_list(uuid)', 'swl_private.v58_check_link_issuer(uuid,uuid,uuid,uuid)', 'swl_private.v59_notice_emit(text,text,text,text,uuid,uuid,uuid,uuid,boolean,uuid)'])}
  LOOP
    IF to_regprocedure(signature) IS NULL THEN
      RAISE EXCEPTION 'PF_CONSOLIDADA_DEPENDENCIA: %',signature;
    END IF;
  END LOOP;
  IF to_regclass('swl_private.player_invitation') IS NULL
     OR to_regclass('swl_private.v59_whatsapp_invitation') IS NULL
     OR to_regclass('swl_private.player_link_audit') IS NULL
     OR (SELECT count(DISTINCT tgfoid) FROM pg_trigger
         WHERE tgrelid='public.swl_live_games'::regclass AND tgenabled IN ('O','A')
           AND tgfoid IN ('swl_private.v59_notice_start_guard()'::regprocedure,
                          'swl_private.v59_notice_game()'::regprocedure)) <> 2
  THEN RAISE EXCEPTION 'PF_CONSOLIDADA_CONTRATO'; END IF;
  FOREACH signature IN ARRAY {array(new)} LOOP
    IF to_regprocedure(signature) {prior} THEN
      RAISE EXCEPTION 'PF_CONSOLIDADA_ESTADO_PREVIO: %',signature;
    END IF;
  END LOOP;
  IF (SELECT count(*) FROM public.swl_live_games
    WHERE regexp_replace(upper(game_pin::text),'^SWL-','') IN ('192233','044847','723115')) <> 3
  THEN RAISE EXCEPTION 'PF_CONSOLIDADA_PARTIDOS_PROTEGIDOS'; END IF;
{policy}
END
$pre$;
CREATE TEMP TABLE pf_consolidada_baseline ON COMMIT DROP AS
SELECT pg_temp.pf_snapshot() AS digest,
  (SELECT jsonb_object_agg(p.oid,to_jsonb(ROW(p.proowner,p.proacl)))
    FROM pg_proc p WHERE p.oid=ANY({array(existing, 'regprocedure')})) AS acl;
""", f"""
DO $post$
DECLARE signature text; rel text;
BEGIN
  IF pg_temp.pf_snapshot() IS DISTINCT FROM
     (SELECT digest FROM pg_temp.pf_consolidada_baseline) THEN
    RAISE EXCEPTION 'PF_CONSOLIDADA_DATOS_CAMBIARON';
  END IF;
  IF (SELECT jsonb_object_agg(p.oid,to_jsonb(ROW(p.proowner,p.proacl)))
        FROM pg_proc p WHERE p.oid=ANY({array(existing, 'regprocedure')})) IS DISTINCT FROM
     (SELECT acl FROM pg_temp.pf_consolidada_baseline) THEN
    RAISE EXCEPTION 'PF_CONSOLIDADA_ACL_CAMBIARON';
  END IF;
{policy}
  FOREACH signature IN ARRAY {array(new)} LOOP
    IF to_regprocedure(signature) {target} THEN
      RAISE EXCEPTION 'PF_CONSOLIDADA_ESTADO_FINAL: %',signature;
    END IF;
    {'' if reverse else """IF NOT has_function_privilege('authenticated',signature,'EXECUTE')
       OR has_function_privilege('anon',signature,'EXECUTE')
       OR has_function_privilege('service_role',signature,'EXECUTE')
       OR NOT EXISTS (SELECT FROM pg_proc WHERE oid=signature::regprocedure
         AND prosecdef AND 'search_path=""'=ANY(proconfig))
    THEN RAISE EXCEPTION 'PF_CONSOLIDADA_RPC: %',signature; END IF;"""}
  END LOOP;
  FOREACH rel IN ARRAY {array(['swl_private.pf_player_registration','swl_private.pf_publication_audit'] + ([] if reverse else ['swl_private.pf_link_request']))}
  LOOP
    IF NOT EXISTS (SELECT FROM pg_class WHERE oid=rel::regclass AND relrowsecurity)
       OR EXISTS (SELECT FROM unnest(ARRAY['anon','authenticated','service_role']) AS r
         WHERE has_table_privilege(r,rel,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'))
    THEN RAISE EXCEPTION 'PF_CONSOLIDADA_RLS: %',rel; END IF;
  END LOOP;
END
$post$;
DROP FUNCTION pg_temp.pf_snapshot();
"""

def compose(name):
    reverse = name == "reversion.sql"
    pre, post = guards(reverse)
    parts = [
        "-- SWL V5.9 LAB. Ante un error, detener el cliente y ejecutar ROLLBACK.",
        "BEGIN;",
        "SET LOCAL lock_timeout='5s';",
        "SET LOCAL statement_timeout='90s';",
        "SET LOCAL row_security=off;",
        "LOCK TABLE " + ",\n  ".join(sorted(relations)) + " IN SHARE ROW EXCLUSIVE MODE;",
        snapshot,
        pre,
    ]
    for source in reversed(order) if reverse else order:
        lines = (folder.parent / source / name).read_text().splitlines()
        assert lines[:2] == ["BEGIN;", "SET LOCAL lock_timeout='5s';"]
        assert lines[-1] == "COMMIT;"
        parts.extend([f"-- {source}/{name}", "\n".join(lines[2:-1])])
    return "\n".join([*parts, post, "COMMIT;", ""])

manifest = []
for name in ("instalacion.sql", "reversion.sql"):
    content = compose(name).encode()
    (folder / name).write_bytes(content)
    manifest.append(f"{sha256(content).hexdigest()}  {name}")
(folder / "SHA256.txt").write_text("\n".join(manifest) + "\n")
