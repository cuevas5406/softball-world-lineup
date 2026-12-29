\set ON_ERROR_STOP on
DO $$ BEGIN
 IF current_database()<>'swl_final_notice_isolated' OR current_setting('server_version_num')<>'170011'
 THEN RAISE EXCEPTION 'Solo base sintética'; END IF;
END $$;
CREATE ROLE anon;
CREATE ROLE authenticated;
CREATE ROLE service_role;
CREATE SCHEMA swl_private;
CREATE TABLE public.swl_live_games(id uuid PRIMARY KEY,status text,swl_cancel_requested_by uuid);
CREATE TABLE public.swl_v56_challenges(id uuid PRIMARY KEY,swl_double_id uuid,swl_double_number smallint,
 status text,game_id uuid,home_team_id uuid,away_team_id uuid,scheduled_at timestamptz);
CREATE TABLE swl_private.v59_notice_inbox(event_key text UNIQUE,challenge_id uuid,invalidated_at timestamptz);
-- Double of the already installed delivery routine: verifies trigger contract,
-- deduplication and revocation, not actual push transport.
CREATE FUNCTION swl_private.v59_notice_emit(text,text,text,text,uuid,uuid,uuid,uuid,boolean DEFAULT false,uuid DEFAULT NULL)
RETURNS void LANGUAGE sql AS $$ INSERT INTO swl_private.v59_notice_inbox(event_key,challenge_id)
VALUES($1,$8) ON CONFLICT DO NOTHING $$;
\ir instalacion.sql
INSERT INTO public.swl_live_games VALUES
('10000000-0000-0000-0000-000000000001','IN_PROGRESS',NULL),
('10000000-0000-0000-0000-000000000002','SCHEDULED',NULL);
INSERT INTO public.swl_v56_challenges
SELECT ('20000000-0000-0000-0000-00000000000'||i)::uuid,'30000000-0000-0000-0000-000000000001',
 i,'ACCEPTED',('10000000-0000-0000-0000-00000000000'||i)::uuid,
 '40000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000002',now()-interval '1 hour'
FROM generate_series(1,2) i;
DO $verify$
DECLARE f uuid:='10000000-0000-0000-0000-000000000001';
 s uuid:='20000000-0000-0000-0000-000000000002';
BEGIN
 IF EXISTS(SELECT FROM swl_private.v59_notice_inbox) THEN RAISE EXCEPTION 'Aviso anticipado'; END IF;
 UPDATE public.swl_live_games SET status='FINAL' WHERE id=f;
 IF (SELECT count(*) FROM swl_private.v59_notice_inbox WHERE challenge_id=s AND invalidated_at IS NULL)<>1
 THEN RAISE EXCEPTION 'Segundo partido no avisado tras hora prevista'; END IF;
 UPDATE public.swl_live_games SET status='OFFICIAL' WHERE id=f;
 IF (SELECT count(*) FROM swl_private.v59_notice_inbox)<>1 THEN RAISE EXCEPTION 'Aviso duplicado por firma'; END IF;
 UPDATE public.swl_live_games SET status='IN_PROGRESS' WHERE id=f;
 IF EXISTS(SELECT FROM swl_private.v59_notice_inbox WHERE invalidated_at IS NULL) THEN RAISE EXCEPTION 'Aviso no invalidado'; END IF;
 -- Finish before accepting the second game.
 UPDATE public.swl_v56_challenges SET status='PENDING' WHERE id=s;
 UPDATE public.swl_live_games SET status='FINAL' WHERE id=f;
 IF EXISTS(SELECT FROM swl_private.v59_notice_inbox WHERE invalidated_at IS NULL) THEN RAISE EXCEPTION 'Aviso de reto aún pendiente'; END IF;
 UPDATE public.swl_v56_challenges SET status='ACCEPTED' WHERE id=s;
 IF (SELECT count(*) FROM swl_private.v59_notice_inbox WHERE invalidated_at IS NULL)<>1 THEN RAISE EXCEPTION 'Aceptación tardía no avisada'; END IF;
 IF has_function_privilege('authenticated','swl_private.v59_double_ready_emit(uuid)','EXECUTE') THEN RAISE EXCEPTION 'Permiso no permitido'; END IF;
END $verify$;
\ir reversion.sql
DO $$ BEGIN IF to_regprocedure('swl_private.v59_double_ready_emit(uuid)') IS NOT NULL THEN RAISE EXCEPTION 'Reversión fallida'; END IF; END $$;
SELECT 'SWL_DOUBLE_READY_ISOLATED_OK' AS result;
