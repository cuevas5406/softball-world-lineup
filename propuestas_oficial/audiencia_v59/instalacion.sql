-- SWL Oficial V5.9 — consulta administrativa de audiencia.
-- Nueva función exclusivamente de lectura. No modifica registros ni políticas existentes.
BEGIN;
CREATE FUNCTION public.swl_pf_backoffice_audience(
 p_view text DEFAULT 'capabilities', p_search text DEFAULT '', p_offset integer DEFAULT 0
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
DECLARE result jsonb; search_term text := lower(left(btrim(coalesce(p_search,'')),100));
BEGIN
 IF auth.uid() IS DISTINCT FROM '1ad85375-eb5d-44ca-9831-5a9e99c421b9'::uuid
 THEN RAISE EXCEPTION 'PF_AUDIENCE_ACCESS' USING ERRCODE='42501'; END IF;
 PERFORM swl_private.pf_backoffice_require('sponsors');
 IF p_view='capabilities' THEN RETURN jsonb_build_object('allowed',true); END IF;
 IF p_view='summary' THEN
  RETURN jsonb_build_object(
   'accounts',(SELECT count(*) FROM auth.users),
   'confirmed',(SELECT count(*) FROM auth.users WHERE email_confirmed_at IS NOT NULL),
   'registered_7d',(SELECT count(*) FROM auth.users WHERE created_at>=now()-interval '7 days'),
   'signin_24h',(SELECT count(*) FROM auth.users WHERE last_sign_in_at>=now()-interval '24 hours'),
   'signin_30d',(SELECT count(*) FROM auth.users WHERE last_sign_in_at>=now()-interval '30 days'),
   'profiles',(SELECT count(*) FROM public.profiles),
   'teams',(SELECT count(*) FROM public.teams),
   'players',(SELECT count(*) FROM public.players),
   'linked_players',(SELECT count(DISTINCT p.player_id) FROM public.profiles p JOIN public.players pl ON pl.id=p.player_id),
   'rostered_players',(SELECT count(DISTINCT player_id) FROM public.rosters WHERE removed_at IS NULL),
   'games',(SELECT count(*) FROM public.swl_live_games),
   'ad_months',(SELECT count(DISTINCT month_utc) FROM swl_private.pf101_ad_monthly),
   'impressions',(SELECT coalesce(sum(impressions),0) FROM swl_private.pf101_ad_monthly),
   'clicks',(SELECT coalesce(sum(clicks),0) FROM swl_private.pf101_ad_monthly),
   'as_of',now());
 END IF;
 IF p_view IS NULL OR p_view NOT IN ('users','teams','players') OR p_offset IS NULL OR p_offset<0
 THEN RAISE EXCEPTION 'PF_AUDIENCE_ARGUMENT' USING ERRCODE='22023'; END IF;
 WITH directory AS (
  SELECT u.id::text AS sort_id, coalesce(nullif(p.full_name,''),'Sin perfil')::text AS name,
   jsonb_build_object('name',coalesce(nullif(p.full_name,''),'Sin perfil'),
    'role',p.role,'confirmed',u.email_confirmed_at IS NOT NULL,
    'registered',u.created_at,'last_sign_in',u.last_sign_in_at) AS row
   FROM auth.users u LEFT JOIN public.profiles p ON p.id=u.id WHERE p_view='users'
  UNION ALL
  SELECT t.id::text, t.name::text, jsonb_build_object('name',t.name,'code',t.team_code,
   'province',t.province,'municipality',t.municipality,'sector',s.sector,
   'registered',t.created_at,'roster_count',(SELECT count(DISTINCT r.player_id)
     FROM public.rosters r WHERE r.team_id=t.id AND r.removed_at IS NULL))
   FROM public.teams t LEFT JOIN swl_private.v59_ranking_team_sectors s ON s.team_id=t.id WHERE p_view='teams'
  UNION ALL
  SELECT pl.id::text, concat_ws(' ',pl.first_name,pl.last_name),
   jsonb_build_object('name',concat_ws(' ',pl.first_name,pl.last_name),
    'code',pl.universal_id,'position',pl.primary_position,'registered',pl.created_at,
    'linked',EXISTS(SELECT FROM public.profiles p WHERE p.player_id=pl.id),
    'teams',coalesce((SELECT jsonb_agg(DISTINCT jsonb_build_object('name',t.name,'province',t.province,'municipality',t.municipality))
      FROM public.rosters r JOIN public.teams t ON t.id=r.team_id WHERE r.player_id=pl.id AND r.removed_at IS NULL),'[]'::jsonb))
   FROM public.players pl WHERE p_view='players'
 ), filtered AS (
  SELECT * FROM directory WHERE search_term='' OR strpos(lower(row::text),search_term)>0
 ), page AS (
  SELECT * FROM filtered ORDER BY lower(name),sort_id LIMIT 50 OFFSET p_offset
 )
 SELECT jsonb_build_object('total',(SELECT count(*) FROM filtered),
  'rows',coalesce((SELECT jsonb_agg(row ORDER BY lower(name),sort_id) FROM page),'[]'::jsonb),
  'offset',p_offset,'limit',50) INTO result;
 RETURN result;
END;
$function$;
REVOKE ALL ON FUNCTION public.swl_pf_backoffice_audience(text,text,integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.swl_pf_backoffice_audience(text,text,integer) TO authenticated;
COMMIT;
