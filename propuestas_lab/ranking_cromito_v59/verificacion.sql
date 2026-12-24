DO $check$
BEGIN
  IF has_function_privilege('anon','public.swl_v59_player_average_cards()','EXECUTE')
     OR has_function_privilege('service_role','public.swl_v59_player_average_cards()','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.swl_v59_player_average_cards()','EXECUTE')
  THEN RAISE EXCEPTION 'RANKING_ACL'; END IF;
END $check$;
SET ROLE authenticated;
DO $check$
BEGIN
  IF EXISTS (SELECT FROM public.swl_v59_player_average_cards())
  THEN RAISE EXCEPTION 'RANKING_WITHOUT_SESSION'; END IF;
END $check$;
SELECT set_config('request.jwt.claim.sub','30000000-0000-0000-0000-000000000001',false);
DO $cards$
DECLARE expected jsonb; actual jsonb; identities jsonb;
BEGIN
  SELECT jsonb_agg(to_jsonb(t) ORDER BY hits DESC, home_runs DESC, name)
    INTO expected FROM public.swl_v59_player_average_leaders() t;
  SELECT jsonb_agg(to_jsonb(t)-'player_id'-'photo_url' ORDER BY hits DESC, home_runs DESC, name),
         jsonb_agg(jsonb_build_array(player_id,photo_url) ORDER BY player_id)
    INTO actual,identities FROM public.swl_v59_player_average_cards() t;
  IF actual IS DISTINCT FROM expected OR jsonb_array_length(actual) IS DISTINCT FROM 2
    OR identities IS DISTINCT FROM '[
      ["00000000-0000-0000-0000-000000000001","https://example.com/jugador-a.png"],
      ["00000000-0000-0000-0000-000000000002",null]
    ]'::jsonb
  THEN RAISE EXCEPTION 'CROMITO_CONTRATO % %',actual,identities; END IF;
END $cards$;
RESET ROLE;
SELECT 'CROMITO_RANK_IDENTITY_PUBLIC_PHOTO_ACL_OK';
