DO $acl$
BEGIN
  IF EXISTS (
    SELECT FROM (VALUES ('public.swl_v59_player_average_by_province(text)'),('public.swl_v59_ranking_provinces()')) f(sig)
    WHERE has_function_privilege('anon',f.sig,'EXECUTE')
       OR has_function_privilege('service_role',f.sig,'EXECUTE')
       OR NOT has_function_privilege('authenticated',f.sig,'EXECUTE')
  ) THEN RAISE EXCEPTION 'PROVINCIA_ACL'; END IF;
END $acl$;
SET ROLE authenticated;
DO $session$
BEGIN
  IF EXISTS (SELECT FROM public.swl_v59_ranking_provinces())
     OR EXISTS (SELECT FROM public.swl_v59_player_average_by_province('Santiago'))
  THEN RAISE EXCEPTION 'PROVINCIA_SESSION_REQUIRED'; END IF;
END $session$;
SELECT set_config('request.jwt.claim.sub','30000000-0000-0000-0000-000000000001',false);
DO $verify$
DECLARE places text[]; s record; v record;
BEGIN
  SELECT array_agg(province ORDER BY province) INTO places FROM public.swl_v59_ranking_provinces();
  IF places IS DISTINCT FROM ARRAY['La Vega','Santiago'] THEN RAISE EXCEPTION 'PROVINCIA_OPTIONS %',places; END IF;
  SELECT * INTO STRICT s FROM public.swl_v59_player_average_by_province('  santiago ');
  IF s.player_id IS DISTINCT FROM '00000000-0000-0000-0000-000000000001'::uuid
     OR (s.place,s.hits,s.at_bats,s.appearances,s.games,s.average) IS DISTINCT FROM (1::bigint,2::bigint,2::bigint,3::bigint,1::bigint,1::numeric)
  THEN RAISE EXCEPTION 'PROVINCIA_SANTIAGO %',row_to_json(s); END IF;
  SELECT count(*) AS total,count(*) FILTER (WHERE place=1 AND hits=2 AND appearances=3 AND games=1 AND average=1) AS tied
    INTO v FROM public.swl_v59_player_average_by_province('La Vega');
  IF v.total<>2 OR v.tied<>2 THEN RAISE EXCEPTION 'PROVINCIA_LA_VEGA %',row_to_json(v); END IF;
  IF EXISTS (SELECT FROM public.swl_v59_player_average_by_province(''))
     OR EXISTS (SELECT FROM public.swl_v59_player_average_by_province('Desconocida'))
     OR (SELECT hits FROM public.swl_v59_player_average_leaders() WHERE home_runs>0) IS DISTINCT FROM 4::bigint
  THEN RAISE EXCEPTION 'PROVINCIA_NATIONAL_CONTRACT'; END IF;
END $verify$;
RESET ROLE;
SELECT 'RANKING_PROVINCIAL_TEAM_MINIMUM_TIES_ACL_OK';
