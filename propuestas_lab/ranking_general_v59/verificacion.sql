DO $check$
BEGIN
  IF has_function_privilege('anon','public.swl_v59_player_hit_leaders()','EXECUTE')
     OR has_function_privilege('service_role','public.swl_v59_player_hit_leaders()','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.swl_v59_player_hit_leaders()','EXECUTE')
  THEN RAISE EXCEPTION 'RANKING_ACL'; END IF;
END $check$;
SET ROLE authenticated;
DO $check$
BEGIN
  IF EXISTS (SELECT FROM public.swl_v59_player_hit_leaders())
  THEN RAISE EXCEPTION 'RANKING_WITHOUT_SESSION'; END IF;
END $check$;
SELECT set_config('request.jwt.claim.sub','30000000-0000-0000-0000-000000000001',false);
DO $check$
DECLARE result jsonb;
BEGIN
  SELECT jsonb_agg(to_jsonb(r) ORDER BY r.place,r.home_runs DESC,r.name) INTO result
  FROM public.swl_v59_player_hit_leaders() r;
  IF result IS DISTINCT FROM '[
    {"place":1,"name":"Pelotero A","hits":2,"home_runs":1},
    {"place":1,"name":"Pelotero B","hits":2,"home_runs":0},
    {"place":3,"name":"Pelotero C","hits":1,"home_runs":0}
  ]'::jsonb THEN RAISE EXCEPTION 'RANKING_RESULT %',result; END IF;
END $check$;
RESET ROLE;
SELECT 'RANKING_OFFICIAL_VISIBILITY_TIES_UNDO_ACL_OK';
