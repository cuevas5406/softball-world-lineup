\set ON_ERROR_STOP on
SELECT current_database()='swl_awards_pilot_isolated' AS isolated \gset
\if :isolated
\else
  \echo 'Database not authorized for this synthetic fixture'
  \quit 1
\endif
CREATE SCHEMA swl_private;
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN;
CREATE FUNCTION swl_private.pf_backoffice_require(text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF $1 <> 'sponsors' OR current_setting('swl.fixture_aal2',true) IS DISTINCT FROM 'yes' THEN
    RAISE EXCEPTION 'MFA required' USING ERRCODE='42501';
  END IF;
END $$;
CREATE FUNCTION swl_private.v59_award_pitching_page(date,text,timestamptz,uuid) RETURNS jsonb LANGUAGE sql AS $$
  SELECT '{"games":[],"teams":[],"certifiedPlayerIds":[],"next":null}'::jsonb
$$;
CREATE FUNCTION swl_private.v59_publish_award(uuid,date,text,text,text,text,text,text,integer,jsonb) RETURNS integer LANGUAGE plpgsql AS $$
BEGIN
  IF $4 <> 'PITCHING' OR $5 IS NOT NULL OR $6 IS NOT NULL OR $7 <> 'PROVISIONAL' THEN RAISE EXCEPTION 'unexpected publication'; END IF;
  RETURN 1;
END $$;
REVOKE ALL ON FUNCTION swl_private.pf_backoffice_require(text),
  swl_private.v59_award_pitching_page(date,text,timestamptz,uuid),
  swl_private.v59_publish_award(uuid,date,text,text,text,text,text,text,integer,jsonb)
FROM PUBLIC,anon,authenticated,service_role;
\ir instalacion.sql
DO $$
DECLARE r text; f text;
BEGIN
  IF (SELECT rolcanlogin OR rolsuper OR rolbypassrls OR rolinherit FROM pg_roles WHERE rolname='swl_awards_pilot') THEN
    RAISE EXCEPTION 'pilot role attributes';
  END IF;
  IF has_function_privilege('swl_awards_pilot','swl_private.v59_award_pitching_page(date,text,timestamptz,uuid)','EXECUTE') OR
     has_function_privilege('swl_awards_pilot','swl_private.v59_publish_award(uuid,date,text,text,text,text,text,text,integer,jsonb)','EXECUTE') THEN
    RAISE EXCEPTION 'direct underlying access';
  END IF;
  FOREACH f IN ARRAY ARRAY['swl_private.v59_award_pilot_page(date,text,timestamptz,uuid)','swl_private.v59_award_pilot_provisional(uuid,date,text,text,integer,jsonb)'] LOOP
    IF NOT has_function_privilege('swl_awards_pilot',f,'EXECUTE') THEN RAISE EXCEPTION 'missing pilot permission'; END IF;
    FOREACH r IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
      IF has_function_privilege(r,f,'EXECUTE') THEN RAISE EXCEPTION 'API leaked access'; END IF;
    END LOOP;
  END LOOP;
END $$;
SET ROLE swl_awards_pilot;
DO $$
BEGIN
  BEGIN
    PERFORM swl_private.v59_award_pilot_page('2026-12-01','MONTH',NULL,NULL);
    RAISE EXCEPTION 'MFA bypass';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END $$;
BEGIN ISOLATION LEVEL REPEATABLE READ;
SET LOCAL swl.fixture_aal2='yes';
DO $$
BEGIN
  IF swl_private.v59_award_pilot_page('2026-12-01','MONTH',NULL,NULL)->'games' <> '[]'::jsonb THEN RAISE EXCEPTION 'source'; END IF;
  IF swl_private.v59_award_pilot_provisional('12345678-1234-1234-1234-123456789abc','2026-12-01','MONTH','test',0,'[]'::jsonb) <> 1 THEN RAISE EXCEPTION 'publication'; END IF;
END $$;
ROLLBACK;
RESET ROLE;
\ir reversion.sql
DO $$
BEGIN
  IF EXISTS(SELECT FROM pg_roles WHERE rolname='swl_awards_pilot') OR
     to_regprocedure('swl_private.v59_award_pilot_page(date,text,timestamptz,uuid)') IS NOT NULL OR
     to_regprocedure('swl_private.v59_publish_award(uuid,date,text,text,text,text,text,text,integer,jsonb)') IS NULL THEN
    RAISE EXCEPTION 'reversion';
  END IF;
END $$;
