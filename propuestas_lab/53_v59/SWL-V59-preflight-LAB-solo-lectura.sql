-- Solicitud de autorización. Ejecutar solo en el proyecto LAB autorizado.
BEGIN TRANSACTION READ ONLY;

WITH expected(signature) AS (VALUES
  ('public.swl_v56_lock_batting_turn(uuid,bigint)'),
  ('public.swl_v56_record_plate_action(uuid,bigint,text,uuid)'),
  ('public.swl_v57_double_play(uuid,bigint,integer)'),
  ('public.swl_v57_double_play_advanced(uuid,bigint,integer,jsonb,text)'),
  ('public.swl_v57_defensive_error(uuid,bigint,text,uuid,jsonb)'),
  ('public.swl_v57_defensive_error_with_cl(uuid,bigint,text,uuid,jsonb)'),
  ('public.swl_v57_batted_ball(uuid,bigint,text,uuid,jsonb)'),
  ('public.swl_v56_special_play(uuid,bigint,text,uuid,jsonb)'),
  ('public.swl_v57_cl_box_evidence(uuid,bigint)'),
  ('public.swl_v57_spectator_box_source(uuid)')
)
SELECT e.signature, p.oid IS NOT NULL AS present, md5(p.prosrc) AS body_md5,
       p.proowner::regrole::text AS owner, p.proacl::text AS explicit_acl,
       pg_catalog.has_function_privilege('anon', p.oid, 'EXECUTE') AS anon_execute,
       pg_catalog.has_function_privilege('authenticated', p.oid, 'EXECUTE') AS authenticated_execute
FROM expected e
LEFT JOIN pg_catalog.pg_proc p ON p.oid = pg_catalog.to_regprocedure(e.signature)
ORDER BY e.signature;

SELECT table_schema, table_name, column_name, data_type, udt_name
FROM information_schema.columns
WHERE (table_schema = 'public' AND table_name IN (
  'players','teams','swl_live_games','swl_game_lineups','swl_game_events',
  'swl_v56_pitching_events','swl_v56_pitcher_changes'
)) OR (table_schema = 'swl_private' AND table_name = 'player_identity')
ORDER BY table_schema, table_name, ordinal_position;

SELECT to_regclass('swl_private.v59_public_player') AS public_player,
       to_regclass('swl_private.v59_sponsor_campaign') AS sponsor_campaign,
       to_regclass('swl_private.v59_ad_admin') AS ad_admin,
       to_regprocedure('public.swl_v59_record_fielding_play(uuid,bigint,text,uuid,jsonb,jsonb)') AS record_fielding;

ROLLBACK;
