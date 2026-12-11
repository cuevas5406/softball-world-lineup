"""Compose the revised dependency cut from reviewed component SQL."""
from hashlib import md5, sha256
import re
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

def array(items, cast="text"):
    return "ARRAY[" + ",\n  ".join(f"'{item}'" for item in items) + f"]::{cast}[]"

snapshot = """
CREATE FUNCTION pg_temp.pf_snapshot(p_include_new boolean) RETURNS jsonb
LANGUAGE plpgsql SET search_path='' AS $snapshot$
DECLARE rel text; digest text; result jsonb := '{}'::jsonb;
BEGIN
  FOR rel IN
    SELECT format('%I.%I',n.nspname,c.relname)
      FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
      WHERE c.relkind IN ('r','p') AND
        (n.nspname IN ('public','swl_private') OR
          (n.nspname='auth' AND c.relname IN ('users','identities','sessions','mfa_factors')))
        AND (p_include_new OR c.relname NOT IN
          ('pf_player_registration','pf_link_request','pf_publication_audit'))
      ORDER BY 1
  LOOP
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
"""

policy = """
  IF has_function_privilege('anon','public.swl_v59_notice_tick()','EXECUTE')
    OR has_function_privilege('authenticated','public.swl_v59_notice_tick()','EXECUTE')
    OR NOT has_function_privilege('service_role','public.swl_v59_notice_tick()','EXECUTE')
  THEN RAISE EXCEPTION 'PF_CONSOLIDADA_ACL_TICK'; END IF;
"""

def definition_checks(name):
    definitions = {}
    for source in order:
        sql = (folder.parent / source / name).read_text()
        for match in re.finditer(
            r"^create or replace function ([\w.]+)\([\s\S]*?\bas\s+(\$\w*\$)([\s\S]*?)\2;",
            sql, re.I | re.M,
        ):
            definitions[match[1]] = match[3]
    assert {signature.split("(")[0] for signature in existing} == set(definitions)
    return " OR\n     ".join(
        f"(SELECT md5(prosrc) FROM pg_proc WHERE oid='{signature}'::regprocedure)"
        f" IS DISTINCT FROM '{md5(definitions[signature.split('(')[0]].encode()).hexdigest()}'"
        for signature in existing
    )


def prerequisite_snapshot():
    skip = array(existing + new, "text")
    return f"""
CREATE FUNCTION pg_temp.pf_catalog() RETURNS jsonb
LANGUAGE sql SET search_path='' AS $catalog$
  SELECT jsonb_build_array(
    (SELECT md5(coalesce(string_agg(md5(to_jsonb(p)::text),'' ORDER BY p.oid),''))
       FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
       WHERE n.nspname IN ('public','swl_private') AND p.prokind IN ('f','p')
         AND p.oid NOT IN (SELECT to_regprocedure(s) FROM unnest({skip}) s
                            WHERE to_regprocedure(s) IS NOT NULL)),
    (SELECT md5(coalesce(string_agg(md5(to_jsonb(t)::text),'' ORDER BY t.oid),''))
       FROM pg_trigger t JOIN pg_class c ON c.oid=t.tgrelid
       JOIN pg_namespace n ON n.oid=c.relnamespace
       WHERE n.nspname IN ('public','swl_private') AND NOT t.tgisinternal)
  )
$catalog$;
"""


def guards(reverse):
    prior = "IS NULL" if reverse else "IS NOT NULL"
    target = "IS NOT NULL" if reverse else "IS NULL"
    empty = "" if reverse else """
  IF to_regclass('swl_private.pf_player_registration') IS NOT NULL
     OR to_regclass('swl_private.pf_link_request') IS NOT NULL
     OR to_regclass('swl_private.pf_publication_audit') IS NOT NULL
  THEN RAISE EXCEPTION 'PF82_TABLAS_PREEXISTENTES'; END IF;
"""
    return f"""
DO $pre$
DECLARE signature text; player_check record; accepts_dh boolean;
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
  IF {definition_checks("instalacion.sql" if reverse else "reversion.sql")}
  THEN RAISE EXCEPTION 'PF82_DEFINICION_PREVIA_DIFERENTE'; END IF;
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('swl_private.v58_check_link_issuer(uuid,uuid,uuid,uuid)'))
       IS DISTINCT FROM '3b70bcc9481930facaca7e1740c0db3a'
     OR (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('swl_private.v58_owner(uuid)'))
       IS DISTINCT FROM '4285245235f49eeaaeaeac5384eb70d6'
     OR EXISTS (SELECT FROM unnest(ARRAY['anon','authenticated','service_role']) r
       WHERE has_function_privilege(r,'swl_private.v58_check_link_issuer(uuid,uuid,uuid,uuid)','EXECUTE'))
     OR NOT EXISTS (SELECT FROM pg_trigger WHERE tgname='v59_notice_request_wake' AND tgenabled='O'
       AND tgrelid='swl_private.v59_notice_inbox'::regclass)
     OR to_regclass('swl_private.pf_document_key') IS NULL
     OR to_regclass('swl_private.pf_challenge_archive') IS NULL
     OR to_regclass('swl_private.v59_fielding_event') IS NULL
     OR to_regclass('swl_private.pf_stadium') IS NULL
     OR to_regclass('swl_private.pf_external_invite') IS NULL
  THEN RAISE EXCEPTION 'PF82_CONTRATO_LAB'; END IF;
  FOREACH signature IN ARRAY {array(new)} LOOP
    IF to_regprocedure(signature) {prior} THEN
      RAISE EXCEPTION 'PF_CONSOLIDADA_ESTADO_PREVIO: %',signature;
    END IF;
  END LOOP;
  IF NOT {str(reverse).lower()} THEN
    FOR player_check IN
      SELECT conname, pg_get_expr(conbin,conrelid) AS expression FROM pg_constraint
      WHERE conrelid='public.players'::regclass AND contype='c'
        AND conkey && ARRAY(SELECT attnum FROM pg_attribute
          WHERE attrelid='public.players'::regclass
            AND attname IN ('primary_position','secondary_position'))
    LOOP
      EXECUTE format(
        'SELECT (%s) IS NOT FALSE FROM (SELECT (jsonb_populate_record(NULL::public.players,'
        'coalesce((SELECT to_jsonb(p) FROM public.players p LIMIT 1),jsonb_build_object())'
        '||jsonb_build_object(''primary_position'',''DH'',''secondary_position'',''1B''))).*) players',
        player_check.expression
      ) INTO accepts_dh;
      IF accepts_dh IS NOT TRUE THEN
        RAISE EXCEPTION 'PF82_DH_NO_ADMITIDO: %',player_check.conname;
      END IF;
    END LOOP;
  END IF;
{empty}
  IF (SELECT count(*) FROM public.swl_live_games
    WHERE regexp_replace(upper(game_pin::text),'^SWL-','') IN ('192233','044847','723115')) <> 3
  THEN RAISE EXCEPTION 'PF_CONSOLIDADA_PARTIDOS_PROTEGIDOS'; END IF;
{policy}
END
$pre$;
CREATE TEMP TABLE pf_consolidada_baseline ON COMMIT DROP AS
SELECT pg_temp.pf_snapshot({str(reverse).lower()}) AS digest, pg_temp.pf_catalog() AS catalog,
  (SELECT jsonb_object_agg(p.oid,to_jsonb(ROW(p.proowner,p.proacl)))
    FROM pg_proc p WHERE p.oid=ANY({array(existing, 'regprocedure')})) AS acl;
""", f"""
DO $post$
DECLARE signature text; rel text;
BEGIN
  IF pg_temp.pf_snapshot({str(reverse).lower()}) IS DISTINCT FROM
     (SELECT digest FROM pg_temp.pf_consolidada_baseline) THEN
    RAISE EXCEPTION 'PF_CONSOLIDADA_DATOS_CAMBIARON';
  END IF;
  IF {definition_checks("reversion.sql" if reverse else "instalacion.sql")}
  THEN RAISE EXCEPTION 'PF82_DEFINICION_FINAL_DIFERENTE'; END IF;
  IF pg_temp.pf_catalog() IS DISTINCT FROM (SELECT catalog FROM pg_temp.pf_consolidada_baseline) THEN
    RAISE EXCEPTION 'PF82_FUNCIONES_O_TRIGGERS_AJENOS_CAMBIARON';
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
  FOREACH rel IN ARRAY {array(['swl_private.pf_player_registration','swl_private.pf_publication_audit'] + ['swl_private.pf_link_request'])}
  LOOP
    IF NOT EXISTS (SELECT FROM pg_class WHERE oid=rel::regclass AND relrowsecurity)
       OR EXISTS (SELECT FROM unnest(ARRAY['anon','authenticated','service_role']) AS r
         WHERE has_table_privilege(r,rel,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'))
    THEN RAISE EXCEPTION 'PF_CONSOLIDADA_RLS: %',rel; END IF;
  END LOOP;
END
$post$;
DROP FUNCTION pg_temp.pf_snapshot(boolean);
DROP FUNCTION pg_temp.pf_catalog();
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
        snapshot,
        prerequisite_snapshot(),
        pre,
    ]
    for source in reversed(order) if reverse else order:
        lines = (folder.parent / source / name).read_text().splitlines()
        assert lines[:2] == ["BEGIN;", "SET LOCAL lock_timeout='5s';"]
        assert lines[-1] == "COMMIT;"
        body = "\n".join(lines[2:-1])
        if reverse:
            body = body.replace("DROP TABLE swl_private.pf_link_request;",
                                "-- Conservar las solicitudes pendientes y su historial.")
        parts.extend([f"-- {source}/{name}", body])
    return "\n".join([*parts, post, "COMMIT;", ""])

manifest = []
for name in ("instalacion.sql", "reversion.sql"):
    content = compose(name).encode()
    (folder / name).write_bytes(content)
    manifest.append(f"{sha256(content).hexdigest()}  {name}")
(folder / "SHA256.txt").write_text("\n".join(manifest) + "\n")
