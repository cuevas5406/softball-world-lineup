\set ON_ERROR_STOP on
BEGIN;
DO $guard$ BEGIN
  IF current_database() <> 'swl_v59_migration_isolated' OR current_setting('server_version_num') <> '170011' THEN
    RAISE EXCEPTION 'SWL_ISOLATED_DB_REQUIRED';
  END IF;
END $guard$;
SET LOCAL lock_timeout='5s';
-- Reconcile legacy constraints without dropping data; equivalent unique index retains the same pair invariant.
CREATE SEQUENCE public.swl_v57_team_code_seq AS bigint START WITH 100000;
ALTER TABLE public.teams ADD COLUMN team_code text DEFAULT ('SWL-'::text||nextval('public.swl_v57_team_code_seq'::regclass)::text);
ALTER TABLE public.teams ALTER COLUMN team_code SET NOT NULL;
CREATE UNIQUE INDEX swl_v57_team_code_unique ON public.teams(team_code);
ALTER TABLE public.rosters ADD COLUMN removed_at timestamptz;
ALTER TABLE public.rosters DROP CONSTRAINT rosters_team_id_fkey;
ALTER TABLE public.rosters DROP CONSTRAINT rosters_player_id_fkey;
ALTER TABLE public.rosters DROP CONSTRAINT rosters_team_id_player_id_key;
ALTER TABLE public.rosters ADD CONSTRAINT rosters_team_id_fkey FOREIGN KEY(team_id) REFERENCES public.teams(id);
ALTER TABLE public.rosters ADD CONSTRAINT rosters_player_id_fkey FOREIGN KEY(player_id) REFERENCES public.players(id);
CREATE UNIQUE INDEX swl_rosters_team_player_unique ON public.rosters(team_id,player_id);
DO $test$ BEGIN
  IF (SELECT count(DISTINCT team_code) FROM public.teams)<>2 OR EXISTS(SELECT FROM public.teams WHERE team_code !~ '^SWL-[0-9]+$') THEN RAISE EXCEPTION 'TEAM_CODE_FAILURE'; END IF;
  IF (SELECT count(*) FROM public.rosters)<>1 OR (SELECT count(*) FROM public.stadiums)<>1 OR (SELECT count(*) FROM public.sponsors)<>1 THEN RAISE EXCEPTION 'LEGACY_ROWS_LOST'; END IF;
  BEGIN DELETE FROM public.teams WHERE id='00000000-0000-4000-8000-000000000001'; RAISE EXCEPTION 'CASCADE_NOT_DISABLED';
  EXCEPTION WHEN foreign_key_violation THEN NULL; END;
  BEGIN DELETE FROM public.players WHERE id='00000000-0000-4000-8000-000000000003'; RAISE EXCEPTION 'CASCADE_NOT_DISABLED';
  EXCEPTION WHEN foreign_key_violation THEN NULL; END;
  BEGIN INSERT INTO public.rosters(id,team_id,player_id) VALUES(gen_random_uuid(),'00000000-0000-4000-8000-000000000001','00000000-0000-4000-8000-000000000003'); RAISE EXCEPTION 'DUPLICATE_ROSTER_ACCEPTED';
  EXCEPTION WHEN unique_violation THEN NULL; END;
END $test$;
SELECT 'SWL_MIGRATION_LEGACY_CONTRACT_OK';
-- Public shared catalog: optional proposer provenance, never ownership. Synthetic rows only.
ALTER TABLE swl_private.pf_stadium ALTER COLUMN team_id DROP NOT NULL;
ALTER TABLE swl_private.pf_stadium DROP CONSTRAINT pf_stadium_team_id_fkey;
ALTER TABLE swl_private.pf_stadium ADD CONSTRAINT pf_stadium_team_id_fkey
 FOREIGN KEY(team_id) REFERENCES public.teams(id) ON DELETE SET NULL;
COMMENT ON COLUMN swl_private.pf_stadium.team_id IS 'Optional proposer provenance; no ownership or exclusive use.';
INSERT INTO public.teams(id,name,province) VALUES('00000000-0000-4000-8000-000000000009','Synthetic proposer C','Synthetic');
INSERT INTO swl_private.pf_stadium(id,team_id,name,province,municipality,latitude,longitude,approved) VALUES
 ('00000000-0000-4000-8000-000000000021',NULL,'Fixture Alpha','Synthetic','Synthetic',10.10000,10.10000,true),
 ('00000000-0000-4000-8000-000000000022',NULL,'Fixture Pending','Synthetic','Synthetic',10.20000,10.20000,false),
 ('00000000-0000-4000-8000-000000000023','00000000-0000-4000-8000-000000000001','Fixture Álpha','Synthetic','Synthetic',10.30000,10.30000,false),
 ('00000000-0000-4000-8000-000000000024','00000000-0000-4000-8000-000000000009','Fixture Public Orphan','Synthetic','Synthetic',10.40000,10.40000,true);
DELETE FROM public.teams WHERE id='00000000-0000-4000-8000-000000000009';
DO $test$ BEGIN
 IF NOT EXISTS (SELECT FROM swl_private.pf_stadium WHERE id='00000000-0000-4000-8000-000000000024' AND team_id IS NULL AND approved) THEN RAISE EXCEPTION 'STADIUM_NOT_INDEPENDENT_OF_PROPOSER'; END IF;
 IF has_table_privilege('authenticated','swl_private.pf_stadium','INSERT') OR has_function_privilege('anon','public.swl_pf_stadium_submit(uuid,text,text,text,text,text,numeric,numeric)','EXECUTE') THEN RAISE EXCEPTION 'ACL_REGRESSION'; END IF;
END $test$;
-- Verify the PUBLIC committed PF91 source indeed exhibits both visibility gaps before adapting.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000011',true);
DO $before$ BEGIN
 IF NOT EXISTS(SELECT FROM public.swl_pf_stadiums(NULL,'Fixture Pending') WHERE id='00000000-0000-4000-8000-000000000022') THEN RAISE EXCEPTION 'BASELINE_LIST_DRIFT'; END IF;
 -- Run inside a subtransaction deliberately rolled back; proves pending challenge was accepted without leaving a record.
 BEGIN PERFORM public.swl_pf_send_challenge_at_stadium('00000000-0000-4000-8000-000000000001','00000000-0000-4000-8000-000000000002',NULL,now(),'00000000-0000-4000-8000-000000000022');
  RAISE EXCEPTION 'EXPECTED_BASELINE_PENDING_ACCEPTED' USING ERRCODE='P0191';
 EXCEPTION WHEN SQLSTATE 'P0191' THEN NULL; END;
END $before$;
RESET ROLE;
SELECT 'SWL_MIGRATION_PF91_BASELINE_REPRODUCED';
-- Exact public-source patch positions; preserve owner/ACL/config, no LAB endpoints.
DO $adapt$
DECLARE target regprocedure; definition text; old text; new text; before jsonb;
BEGIN
 FOR target,old,new IN VALUES
  ('public.swl_pf_stadium_submit(uuid,text,text,text,text,text,numeric,numeric)'::regprocedure,
   'ORDER BY (s.team_id=p_team) DESC,s.approved DESC,s.id LIMIT 1;',
   'ORDER BY s.approved DESC,COALESCE(s.team_id=p_team,false) DESC,s.id LIMIT 1;'),
  ('public.swl_pf_stadiums(uuid,text)'::regprocedure,
   'WHERE auth.uid() IS NOT NULL',
   'WHERE auth.uid() IS NOT NULL AND (s.approved OR (s.team_id=p_team AND public.swl_can_manage_roster(p_team)))'),
  ('public.swl_pf_send_challenge_at_stadium(uuid,uuid,text,timestamptz,uuid)'::regprocedure,
   'WHERE m.source_id=p_stadium_id),p_stadium_id)',
   'WHERE m.source_id=p_stadium_id),p_stadium_id) AND s.approved')
 LOOP
  SELECT pg_get_functiondef(target),to_jsonb(p)-'prosrc' INTO STRICT definition,before FROM pg_proc p WHERE p.oid=target;
  IF cardinality(string_to_array(definition,old))<>2 THEN RAISE EXCEPTION 'UNEXPECTED_RPC_SOURCE'; END IF;
  EXECUTE replace(definition,old,new);
  IF before IS DISTINCT FROM (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) THEN RAISE EXCEPTION 'RPC_METADATA_CHANGED'; END IF;
 END LOOP;
END $adapt$;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000011',true);
DO $test$
DECLARE result uuid;
BEGIN
 IF EXISTS(SELECT FROM public.swl_pf_stadiums(NULL,'Fixture Pending')) THEN RAISE EXCEPTION 'PENDING_IMPORTED_VISIBLE'; END IF;
 IF NOT EXISTS(SELECT FROM public.swl_pf_stadiums(NULL,'Fixture Alpha') WHERE id='00000000-0000-4000-8000-000000000021') THEN RAISE EXCEPTION 'APPROVED_IMPORTED_INVISIBLE'; END IF;
 IF NOT EXISTS(SELECT FROM public.swl_pf_stadiums('00000000-0000-4000-8000-000000000001','Fixture Álpha') WHERE id='00000000-0000-4000-8000-000000000023') THEN RAISE EXCEPTION 'OWN_PENDING_INVISIBLE'; END IF;
 result:=public.swl_pf_stadium_submit('00000000-0000-4000-8000-000000000001','Fixture Alpha','Synthetic','Synthetic','','',10.1,10.1);
 IF result<>'00000000-0000-4000-8000-000000000021' THEN RAISE EXCEPTION 'DEDUPE_SHARED_APPROVED_PRIORITY_FAILED'; END IF;
 BEGIN PERFORM public.swl_pf_send_challenge_at_stadium('00000000-0000-4000-8000-000000000001','00000000-0000-4000-8000-000000000002',NULL,now(),'00000000-0000-4000-8000-000000000022'); RAISE EXCEPTION 'PENDING_CHALLENGE_ACCEPTED'; EXCEPTION WHEN invalid_parameter_value THEN NULL; END;
 PERFORM public.swl_pf_send_challenge_at_stadium('00000000-0000-4000-8000-000000000001','00000000-0000-4000-8000-000000000002',NULL,now(),'00000000-0000-4000-8000-000000000021');
 BEGIN INSERT INTO swl_private.pf_stadium(name,province,municipality,latitude,longitude) VALUES('Bypass','Synthetic','Synthetic',10.6,10.6); RAISE EXCEPTION 'DIRECT_CATALOG_WRITE_ACCEPTED'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $test$;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000012',true);
DO $test$
DECLARE result uuid;
BEGIN
 IF EXISTS(SELECT FROM public.swl_pf_stadiums('00000000-0000-4000-8000-000000000001','Fixture Álpha')) THEN RAISE EXCEPTION 'OTHER_TEAM_PENDING_VISIBLE'; END IF;
 result:=public.swl_pf_stadium_submit('00000000-0000-4000-8000-000000000002','Fixture Alpha','Synthetic','Synthetic','','',10.1,10.1);
 IF result<>'00000000-0000-4000-8000-000000000021' THEN RAISE EXCEPTION 'DEDUPE_APPROVED_PRIORITY_FAILED'; END IF;
 PERFORM public.swl_pf_send_challenge_at_stadium('00000000-0000-4000-8000-000000000002','00000000-0000-4000-8000-000000000001',NULL,now(),'00000000-0000-4000-8000-000000000021');
 BEGIN PERFORM public.swl_pf_stadium_submit('00000000-0000-4000-8000-000000000001','Outsider','Synthetic','Synthetic','','',10.9,10.9); RAISE EXCEPTION 'UNAUTHORIZED_SUBMIT_ACCEPTED'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $test$;
RESET ROLE;
DO $test$ BEGIN
 IF (SELECT count(*) FROM public.swl_v56_challenges)<>2 OR (SELECT count(*) FROM swl_private.pf_challenge_stadium
 WHERE stadium_id='00000000-0000-4000-8000-000000000021')<>2 THEN RAISE EXCEPTION 'SHARED_APPROVED_CHALLENGES_NOT_LINKED'; END IF;
 IF (SELECT count(*) FROM swl_private.pf_stadium)<>4 THEN RAISE EXCEPTION 'DEDUPE_DUPLICATE'; END IF;
END $test$;
SELECT 'SWL_MIGRATION_STADIUM_CONTRACT_OK';
SELECT 'SWL_MIGRATION_SHARED_STADIUM_TWO_TEAMS_OK';
ROLLBACK;
