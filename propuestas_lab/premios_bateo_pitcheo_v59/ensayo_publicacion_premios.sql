\set ON_ERROR_STOP on
\ir ensayo_puntaje_bateo.sql
\ir fuente_bateo.sql
\ir puntaje_bateo.sql
\ir resultados_compartidos.sql
\ir publicacion_premios.sql

INSERT INTO swl_private.v59_award_publication_rules VALUES
  ('BATTING','sintetica-1',true),('PITCHING','sintetica-1',false);

DO $verify$
DECLARE
  starts date := (date_trunc('year', now() AT TIME ZONE 'America/Santo_Domingo') -
                  interval '10 months')::date;
  receipt uuid := '90000000-0000-0000-0000-000000000001';
  provisional uuid := '90000000-0000-0000-0000-000000000002';
  closed uuid := '90000000-0000-0000-0000-000000000003';
  retry uuid := '90000000-0000-0000-0000-000000000004';
  signature text := 'swl_private.v59_publish_award(uuid,date,text,text,text,text,text,text,integer,jsonb)';
  one jsonb := '{"playerId":"00000000-0000-0000-0000-000000000001","place":1,"score":85,"stats":{"era":2.5}}';
  two jsonb := '{"playerId":"00000000-0000-0000-0000-000000000002","place":1,"score":85,"stats":{"era":2.8}}';
  board jsonb;
  initial_revision integer;
  retried_revision integer;
BEGIN
  initial_revision := swl_private.v59_publish_batting_award(provisional,starts,'MONTH',
    'Santo Domingo','Santo Domingo Oeste','PROVISIONAL','sintetica-1');
  retried_revision := swl_private.v59_publish_batting_award(provisional,starts,'MONTH',
    'Santo Domingo','Santo Domingo Oeste','PROVISIONAL','sintetica-1');
  IF initial_revision <> 1 OR retried_revision <> initial_revision THEN
    RAISE EXCEPTION 'SWL_AWARD_BATTING_IDEMPOTENCE';
  END IF;
  BEGIN
    PERFORM swl_private.v59_publish_batting_award(closed,starts,'MONTH',
      'Santo Domingo','Santo Domingo Oeste','OFFICIAL','sintetica-1');
    RAISE EXCEPTION 'Se publicó con créditos incompletos';
  EXCEPTION WHEN object_not_in_prerequisite_state THEN
    IF SQLERRM <> 'SWL_AWARD_PERIOD_OR_COVERAGE_PENDING' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM swl_private.v59_publish_award(receipt,starts,'MONTH','PITCHING',NULL,NULL,
      'OFFICIAL','sintetica-1',0,jsonb_build_array(one,two));
    RAISE EXCEPTION 'Se publicó un premio oficial sin regla aprobada';
  EXCEPTION WHEN object_not_in_prerequisite_state THEN
    IF SQLERRM <> 'SWL_AWARD_RULES_NOT_APPROVED' THEN RAISE; END IF;
  END;

  UPDATE swl_private.v59_award_publication_rules SET official_approved=true WHERE award_kind='PITCHING';
  initial_revision := swl_private.v59_publish_award(receipt,starts,'MONTH','PITCHING',NULL,NULL,
    'OFFICIAL','sintetica-1',0,jsonb_build_array(one,two));
  retried_revision := swl_private.v59_publish_award(receipt,starts,'MONTH','PITCHING',NULL,NULL,
    'OFFICIAL','sintetica-1',0,jsonb_build_array(two,one));
  IF initial_revision <> 1 OR retried_revision <> initial_revision THEN
    RAISE EXCEPTION 'SWL_AWARD_PITCHING_IDEMPOTENCE';
  END IF;

  BEGIN
    PERFORM swl_private.v59_publish_award(receipt,starts,'MONTH','PITCHING',NULL,NULL,
      'OFFICIAL','sintetica-1',0,jsonb_build_array(one));
    RAISE EXCEPTION 'Se reutilizó una operación con otro resultado';
  EXCEPTION WHEN invalid_parameter_value THEN
    IF SQLERRM <> 'SWL_AWARD_PUBLICATION_ID_CONFLICT' THEN RAISE; END IF;
  END;
  BEGIN
    PERFORM swl_private.v59_publish_award(retry,starts,'MONTH','PITCHING',NULL,NULL,
      'OFFICIAL','sintetica-1',0,jsonb_build_array(one,two || '{"score":86}'::jsonb));
    RAISE EXCEPTION 'Se aceptó un empate con puntajes distintos';
  EXCEPTION WHEN invalid_parameter_value THEN
    IF SQLERRM <> 'SWL_AWARD_INVALID_STANDINGS_ORDER' THEN RAISE; END IF;
  END;

  PERFORM set_config('request.jwt.claim.sub','30000000-0000-0000-0000-000000000001',false);
  board := public.swl_v59_award_standings(starts,'MONTH','PITCHING');
  IF board->>'state' IS DISTINCT FROM 'OFFICIAL'
     OR jsonb_array_length(board->'positions') IS DISTINCT FROM 2
     OR board->'positions'->1->>'place' IS DISTINCT FROM '1'
     OR (SELECT count(*) FROM swl_private.v59_award_revisions) <> 2
     OR has_function_privilege('anon',signature,'EXECUTE')
     OR has_function_privilege('authenticated',signature,'EXECUTE')
     OR has_function_privilege('service_role',signature,'EXECUTE')
  THEN RAISE EXCEPTION 'SWL_AWARD_PUBLISHER_CONTRACT'; END IF;
END
$verify$;

\ir reversion_publicacion_premios.sql
DO $verify$
BEGIN
  IF to_regprocedure('swl_private.v59_publish_batting_award(uuid,date,text,text,text,text,text)') IS NOT NULL
     OR to_regclass('swl_private.v59_award_publication_rules') IS NOT NULL
     OR (SELECT count(*) FROM swl_private.v59_award_revisions WHERE published_at IS NOT NULL) <> 2
  THEN RAISE EXCEPTION 'SWL_AWARD_PUBLISHER_REVERSION'; END IF;
END
$verify$;
\ir reversion_resultados_compartidos.sql
\ir reversion_puntaje_bateo.sql
\ir reversion_fuente_bateo.sql
