-- Only for isolated, disposable PostgreSQL.
CREATE ROLE anon;
CREATE ROLE authenticated;
CREATE SCHEMA auth;
CREATE SCHEMA swl_private;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('test.uid',true),'')::uuid $$;
CREATE FUNCTION swl_private.pf_backoffice_require(text) RETURNS void LANGUAGE plpgsql AS $$ BEGIN IF current_setting('test.aal',true) IS DISTINCT FROM 'aal2' OR current_setting('test.sponsor',true) IS DISTINCT FROM 'yes' THEN RAISE EXCEPTION 'denied' USING ERRCODE='42501'; END IF; END $$;
CREATE TABLE auth.users(id uuid primary key,email_confirmed_at timestamptz,created_at timestamptz,last_sign_in_at timestamptz);
CREATE TABLE public.profiles(id uuid primary key,full_name text,role text,player_id uuid);
CREATE TABLE public.players(id uuid primary key,first_name text,last_name text,universal_id text,primary_position text,created_at timestamptz);
CREATE TABLE public.teams(id uuid primary key,name text,team_code text,province text,municipality text,created_at timestamptz);
CREATE TABLE public.rosters(team_id uuid,player_id uuid,removed_at timestamptz);
CREATE TABLE public.swl_live_games(id uuid primary key);
CREATE TABLE swl_private.v59_ranking_team_sectors(team_id uuid primary key,sector text);
CREATE TABLE swl_private.pf101_ad_monthly(month_utc date,impressions bigint,clicks bigint);
INSERT INTO auth.users VALUES ('1ad85375-eb5d-44ca-9831-5a9e99c421b9',now(),now(),now()),('00000000-0000-0000-0000-000000000001',null,now(),null);
INSERT INTO public.players VALUES ('00000000-0000-0000-0000-000000000002','Jugador','Prueba','SWL-TEST','P',now());
INSERT INTO public.profiles VALUES ('00000000-0000-0000-0000-000000000001','Perfil prueba','Pelotero','00000000-0000-0000-0000-000000000002');
INSERT INTO public.teams VALUES ('00000000-0000-0000-0000-000000000003','Equipo prueba','SWL-T','Santo Domingo','Este',now());
INSERT INTO public.rosters VALUES ('00000000-0000-0000-0000-000000000003','00000000-0000-0000-0000-000000000002',null);
INSERT INTO swl_private.pf101_ad_monthly VALUES (current_date,12,2);
\ir instalacion.sql
DO $$ BEGIN
 IF has_function_privilege('anon','public.swl_pf_backoffice_audience(text,text,integer)','EXECUTE') THEN RAISE EXCEPTION 'anon access'; END IF;
 IF NOT has_function_privilege('authenticated','public.swl_pf_backoffice_audience(text,text,integer)','EXECUTE') THEN RAISE EXCEPTION 'auth missing'; END IF;
END $$;
SET ROLE authenticated;
SET test.uid='00000000-0000-0000-0000-000000000001';
SET test.aal='aal2';
SET test.sponsor='yes';
DO $$ BEGIN
 BEGIN PERFORM public.swl_pf_backoffice_audience(); RAISE EXCEPTION 'different sponsor allowed'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $$;
SET test.uid='1ad85375-eb5d-44ca-9831-5a9e99c421b9';
SET test.aal='aal1';
DO $$ BEGIN
 BEGIN PERFORM public.swl_pf_backoffice_audience(); RAISE EXCEPTION 'aal1 allowed'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $$;
SET test.aal='aal2';
SET test.sponsor='no';
DO $$ BEGIN
 BEGIN PERFORM public.swl_pf_backoffice_audience(); RAISE EXCEPTION 'revoked sponsor allowed'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $$;
SET test.sponsor='yes';
BEGIN READ ONLY;
DO $$ DECLARE x jsonb; BEGIN
 x:=public.swl_pf_backoffice_audience('summary');
 IF x->>'accounts'<>'2' OR x->>'confirmed'<>'1' OR x->>'linked_players'<>'1' OR x->>'impressions'<>'12' OR x->>'clicks'<>'2' THEN RAISE EXCEPTION 'summary wrong %',x; END IF;
 x:=public.swl_pf_backoffice_audience('users');IF x->>'total'<>'2' OR jsonb_array_length(x->'rows')<>2 THEN RAISE EXCEPTION 'directory wrong';END IF;
 x:=public.swl_pf_backoffice_audience('players','santo domingo');IF x->>'total'<>'1' THEN RAISE EXCEPTION 'players wrong';END IF;
 x:=public.swl_pf_backoffice_audience('teams','swl-t');IF x->>'total'<>'1' THEN RAISE EXCEPTION 'teams wrong';END IF;
 x:=public.swl_pf_backoffice_audience('users','nonexistent');IF x->>'total'<>'0' THEN RAISE EXCEPTION 'filter wrong';END IF;
 x:=public.swl_pf_backoffice_audience('users','',50);IF jsonb_array_length(x->'rows')<>0 THEN RAISE EXCEPTION 'page wrong';END IF;
 BEGIN PERFORM public.swl_pf_backoffice_audience('users','',-1); RAISE EXCEPTION 'offset allowed'; EXCEPTION WHEN invalid_parameter_value THEN NULL; END;
END $$;
COMMIT;
RESET ROLE;
\ir reversion.sql
DO $$ BEGIN IF to_regprocedure('public.swl_pf_backoffice_audience(text,text,integer)') IS NOT NULL THEN RAISE EXCEPTION 'reversal failed'; END IF; IF (SELECT count(*) FROM auth.users)<>2 THEN RAISE EXCEPTION 'data changed'; END IF; END $$;
SELECT 'PASS: isolated owner, MFA, sponsor, filtering, paging, read only, reversal';
