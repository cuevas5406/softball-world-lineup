DO $acl$
BEGIN
  IF has_function_privilege('anon','public.swl_v59_player_average_by_province(text)','EXECUTE')
     OR has_function_privilege('anon','public.swl_v59_ranking_provinces()','EXECUTE')
     OR has_function_privilege('authenticated','swl_private.v59_ranking_province_label(text)','EXECUTE')
  THEN RAISE EXCEPTION 'NORMALIZED_PROVINCE_ACL'; END IF;
END $acl$;
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','30000000-0000-0000-0000-000000000001',false);
DO $verify$
DECLARE places text[]; canonical jsonb; alias jsonb; total integer;
BEGIN
  SELECT array_agg(province ORDER BY province) INTO places FROM public.swl_v59_ranking_provinces();
  IF places IS DISTINCT FROM ARRAY['Santiago','Santo Domingo'] THEN RAISE EXCEPTION 'NORMALIZED_PROVINCE_OPTIONS %',places; END IF;
  SELECT jsonb_agg(to_jsonb(c) ORDER BY player_id) INTO canonical FROM public.swl_v59_player_average_by_province('Santo Domingo') c;
  SELECT jsonb_agg(to_jsonb(c) ORDER BY player_id) INTO alias FROM public.swl_v59_player_average_by_province('  santo domingo oeste ') c;
  IF jsonb_array_length(canonical) IS DISTINCT FROM 2 OR alias IS DISTINCT FROM canonical
  THEN RAISE EXCEPTION 'NORMALIZED_PROVINCE_ALIAS'; END IF;
  SELECT count(*) INTO total FROM public.swl_v59_player_average_by_province('Santo Domingo')
   WHERE games=2 AND hits=4 AND average=1 AND place=1;
  IF total<>2 OR EXISTS (SELECT FROM public.swl_v59_player_average_by_province('Santiago')) THEN
    RAISE EXCEPTION 'NORMALIZED_PROVINCE_CREDITS';
  END IF;
END $verify$;
RESET ROLE;
SELECT 'RANKING_PROVINCE_ALIAS_CREDITS_ACL_OK';
