\set ON_ERROR_STOP on
\ir ensayo_fuente_bateo.sql
\ir resultados_compartidos.sql

CREATE TEMP TABLE periods AS
SELECT (date_trunc('year', now() AT TIME ZONE 'America/Santo_Domingo') -
        interval '1 year')::date AS month_start;
GRANT SELECT ON periods TO authenticated;

DO $fixture$
DECLARE
  starts date := (SELECT month_start FROM periods);
  snapshot bigint;
  a uuid := '00000000-0000-0000-0000-000000000001';
  b uuid := '00000000-0000-0000-0000-000000000002';
  c uuid := '00000000-0000-0000-0000-000000000003';
BEGIN
  INSERT INTO swl_private.v59_award_revisions
    (period_start,period_kind,award_kind,revision,rules_version,state)
  VALUES (starts,'MONTH','BATTING',1,'sintetica-1','PROVISIONAL'),
         (starts,'MONTH','BATTING',2,'sintetica-1','OFFICIAL'),
         (starts,'MONTH','BATTING',3,'sintetica-1','OFFICIAL'),
         (starts,'MONTH','BATTING',4,'sintetica-1','PROVISIONAL');

  SELECT id INTO snapshot FROM swl_private.v59_award_revisions WHERE revision=2;
  INSERT INTO swl_private.v59_award_positions VALUES
    (snapshot,a,1,90,'{"hits":15,"extra":"interno","rbi":"pendiente"}'),
    (snapshot,b,1,90,'{"hits":15}'), (snapshot,c,3,72,'{"hits":12}');
  UPDATE swl_private.v59_award_revisions SET published_at=now() WHERE revision IN (1,2,4);

  INSERT INTO swl_private.v59_award_revisions
    (period_start,period_kind,award_kind,province,municipality,revision,rules_version,state)
  VALUES (starts,'YEAR','PITCHING','santo domingo','Santo Domingo Oeste',1,'sintetica-1','OFFICIAL')
  RETURNING id INTO snapshot;
  INSERT INTO swl_private.v59_award_positions VALUES (snapshot,c,1,100,'{"outs":27,"era":2.5}');
  UPDATE swl_private.v59_award_revisions SET published_at=now() WHERE id=snapshot;

  BEGIN
    UPDATE swl_private.v59_award_positions SET score=30 WHERE revision_id=snapshot;
    RAISE EXCEPTION 'La posición publicada se modificó';
  EXCEPTION WHEN object_not_in_prerequisite_state THEN
    IF SQLERRM <> 'SWL_AWARD_REVISION_FROZEN' THEN RAISE; END IF;
  END;
  BEGIN
    DELETE FROM swl_private.v59_award_revisions WHERE id=snapshot;
    RAISE EXCEPTION 'La revisión publicada se eliminó';
  EXCEPTION WHEN object_not_in_prerequisite_state THEN
    IF SQLERRM <> 'SWL_AWARD_REVISION_FROZEN' THEN RAISE; END IF;
  END;
  BEGIN
    INSERT INTO swl_private.v59_award_positions VALUES (snapshot,a,2,50,'{}');
    RAISE EXCEPTION 'Se agregó una posición a una revisión publicada';
  EXCEPTION WHEN object_not_in_prerequisite_state THEN
    IF SQLERRM <> 'SWL_AWARD_REVISION_FROZEN' THEN RAISE; END IF;
  END;

  IF has_table_privilege('authenticated','swl_private.v59_award_positions','SELECT,INSERT,UPDATE,DELETE')
     OR has_table_privilege('service_role','swl_private.v59_award_revisions','SELECT,INSERT,UPDATE,DELETE')
     OR has_function_privilege('anon','public.swl_v59_award_standings(date,text,text,text,text)','EXECUTE')
  THEN RAISE EXCEPTION 'SWL_AWARD_RESULT_ACL'; END IF;
END
$fixture$;

SET ROLE authenticated;
DO $verify$
DECLARE
  starts date := (SELECT month_start FROM periods);
  batting jsonb;
  pitching jsonb;
  other_account jsonb;
BEGIN
  BEGIN
    PERFORM public.swl_v59_award_standings(starts,'MONTH','BATTING');
    RAISE EXCEPTION 'Resultado visible sin sesión';
  EXCEPTION WHEN insufficient_privilege THEN
    IF SQLERRM <> 'SWL_AWARD_AUTH_REQUIRED' THEN RAISE; END IF;
  END;
  PERFORM set_config('request.jwt.claim.sub','30000000-0000-0000-0000-000000000001',false);
  batting := public.swl_v59_award_standings(starts,'MONTH','BATTING');
  pitching := public.swl_v59_award_standings(starts,'YEAR','PITCHING','Santo Domingo','Santo Domingo Oeste');
  PERFORM set_config('request.jwt.claim.sub','30000000-0000-0000-0000-000000000002',false);
  other_account := public.swl_v59_award_standings(starts,'MONTH','BATTING');
  IF batting IS DISTINCT FROM other_account
     OR batting->>'revision' IS DISTINCT FROM '2'
     OR batting->>'state' IS DISTINCT FROM 'OFFICIAL'
     OR (SELECT jsonb_agg(e->'place') FROM jsonb_array_elements(batting->'positions') e)
        IS DISTINCT FROM '[1,1,3]'::jsonb
     OR batting->'positions'->0->>'photoUrl' IS DISTINCT FROM 'https://example.com/jugador-a.png'
     OR batting->'positions'->0->'stats' IS DISTINCT FROM '{"hits":15}'::jsonb
     OR pitching->'positions'->0->'stats'->>'era' IS DISTINCT FROM '2.5'
     OR public.swl_v59_award_standings(starts,'YEAR','PITCHING') IS NOT NULL
  THEN RAISE EXCEPTION 'SWL_AWARD_SHARED_RESULT'; END IF;
END
$verify$;
RESET ROLE;

INSERT INTO swl_private.v59_public_player VALUES ('00000000-0000-0000-0000-000000000001',false);
DO $verify_revocation$
DECLARE
  starts date := (SELECT month_start FROM periods);
  outcome jsonb;
BEGIN
  outcome := public.swl_v59_award_standings(starts,'MONTH','BATTING');
  IF (SELECT jsonb_agg(e->'place') FROM jsonb_array_elements(outcome->'positions') e)
     IS DISTINCT FROM '[1,3]'::jsonb THEN
    RAISE EXCEPTION 'SWL_AWARD_PRIVACY_REVOCATION';
  END IF;
END
$verify_revocation$;

\ir reversion_resultados_compartidos.sql
DO $verify$
BEGIN
  IF to_regprocedure('public.swl_v59_award_standings(date,text,text,text,text)') IS NOT NULL
     OR to_regclass('swl_private.v59_award_revisions') IS NOT NULL
     OR to_regprocedure('public.swl_v59_fan_players(text,uuid,uuid,integer,integer)') IS NULL
  THEN RAISE EXCEPTION 'SWL_AWARD_SHARED_RESULTS_REVERSION'; END IF;
END
$verify$;
