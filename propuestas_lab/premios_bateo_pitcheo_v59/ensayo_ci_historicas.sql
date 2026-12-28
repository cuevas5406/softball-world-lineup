\set ON_ERROR_STOP on
DO $guard$
BEGIN
 IF current_database() <> 'swl_historical_rbi_isolated' THEN
  RAISE EXCEPTION 'SWL_SYNTHETIC_DATABASE_REQUIRED';
 END IF;
END
$guard$;

\ir ../ranking_provincia_normalizada_v59/fixture_aislado.sql
-- La ruta apunta a la definición archivada de game_batting del paquete 103.
\i :archived_game_batting

INSERT INTO public.swl_live_games
VALUES ('70000000-0000-0000-0000-000000000001','OFFICIAL',now(),19,
        '20000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000002',11,0);
INSERT INTO public.swl_game_events
SELECT '70000000-0000-0000-0000-000000000001',v,
       '20000000-0000-0000-0000-000000000001',kind,
       data || '{"batter_id":"00000000-0000-0000-0000-000000000001"}'::jsonb
FROM (VALUES
 (1,'HIT','{"batter_base":4,"runs":1,"rbi":1}'::jsonb),
 (2,'HIT','{"batter_base":4,"runs":1,"rbi":1}'::jsonb),
 (3,'HIT','{"batter_base":4,"runs":1,"rbi":1}'::jsonb),
 (4,'HIT','{"batter_base":4,"runs":3,"rbi":3}'::jsonb),
 (5,'HIT','{"batter_base":4,"runs":4}'::jsonb),
 (6,'HIT','{"batter_base":4,"runs":1}'::jsonb),
 (7,'HIT','{"batter_base":3,"runs":0}'::jsonb),
 (8,'HIT','{"batter_base":1,"runs":0,"rbi":0}'::jsonb),
 (9,'HIT','{"batter_base":4,"runs":4}'::jsonb),
 (10,'UNDO_OUT','{"reverts_version":9}'::jsonb)
) fixture(v,kind,data);

\ir ci_historicas.sql
DO $verify$
DECLARE signature text := 'swl_private.v59_game_batting_rbi(text,jsonb,boolean)';
BEGIN
 IF NOT EXISTS (SELECT FROM swl_private.game_batting('70000000-0000-0000-0000-000000000001')
                WHERE h=8 AND hr=6 AND rbi=11)
    OR swl_private.v59_game_batting_rbi('BALL','{"plate_appearance_completed":true}',true) IS NOT NULL
    OR swl_private.v59_game_batting_rbi('HIT','{"batter_base":1,"runs":2}',true) IS NOT NULL
    OR swl_private.v59_game_batting_rbi('HIT','{"batter_base":4,"runs":4}',false) IS NOT NULL
    OR swl_private.v59_game_batting_rbi('HIT','{"batter_base":4,"runs":4,"rbis":1}',true) IS DISTINCT FROM 1
    OR has_function_privilege('authenticated',signature,'EXECUTE')
    OR has_function_privilege('anon',signature,'EXECUTE')
 THEN RAISE EXCEPTION 'SWL_HISTORICAL_RBI_INVARIANT'; END IF;
END
$verify$;

INSERT INTO public.swl_game_events
VALUES ('70000000-0000-0000-0000-000000000001',11,'20000000-0000-0000-0000-000000000001',
        'BALL','{"batter_id":"00000000-0000-0000-0000-000000000001","plate_appearance_completed":true}');
DO $walk$
BEGIN
 IF NOT EXISTS (SELECT FROM swl_private.game_batting('70000000-0000-0000-0000-000000000001')
                WHERE h=8 AND hr=6 AND bb=1 AND rbi IS NULL)
 THEN RAISE EXCEPTION 'SWL_HISTORICAL_RBI_UNKNOWN_WALK'; END IF;
END
$walk$;

\ir reversion_ci_historicas.sql
DO $rollback$
BEGIN
 IF to_regprocedure('swl_private.v59_game_batting_rbi(text,jsonb,boolean)') IS NOT NULL
    OR (SELECT md5(prosrc) FROM pg_proc
        WHERE oid=to_regprocedure('swl_private.game_batting(uuid,uuid)'))
        IS DISTINCT FROM 'e8cea30f6db71e51dbfa9912e4852696'
    OR (SELECT count(*) FROM public.swl_game_events WHERE game_id='70000000-0000-0000-0000-000000000001') <> 11
 THEN RAISE EXCEPTION 'SWL_HISTORICAL_RBI_REVERSION'; END IF;
END
$rollback$;
SELECT 'SWL_HISTORICAL_RBI_ISOLATED_OK' AS result;
