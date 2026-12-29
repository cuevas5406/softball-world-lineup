BEGIN;
SET LOCAL lock_timeout='5s';

-- Live ranking is not an award publication. Reuse approved credit/score rules,
-- which read only official games, and compute positions per selected territory.
CREATE FUNCTION public.swl_v59_live_batting_top(
 p_start date,p_period text,p_province text DEFAULT NULL,p_municipality text DEFAULT NULL,p_limit integer DEFAULT 100
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE payload jsonb;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'SWL_AWARD_AUTH_REQUIRED' USING ERRCODE='42501'; END IF;
 IF p_limit IS NULL OR p_limit NOT IN (5,10,20,50,100) THEN
   RAISE EXCEPTION 'SWL_RANKING_INVALID_LIMIT' USING ERRCODE='22023';
 END IF;
 SELECT jsonb_build_object('state','LIVE','revision',0,'periodStart',p_start,'period',p_period,
   'positions',coalesce(jsonb_agg(jsonb_build_object(
     'place',s.place,'score',s.score,'playerId',s.player_id,
     'name',concat_ws(' ',p.first_name,p.last_name),'photoUrl',profile.photo_url,
     'stats',s.stats) ORDER BY s.place,s.player_id),'[]'::jsonb))
 INTO payload
 FROM swl_private.v59_award_batting_ranking_scores(p_start,p_period,p_province,p_municipality) s
 JOIN public.players p ON p.id=s.player_id
 LEFT JOIN LATERAL public.swl_v59_fan_players(p_player_id=>s.player_id,p_limit=>1) profile ON true
 WHERE s.place BETWEEN 1 AND p_limit AND s.score IS NOT NULL
   AND swl_private.v59_fan_can_list(s.player_id);
 RETURN payload;
END $$;
REVOKE ALL ON FUNCTION public.swl_v59_live_batting_top(date,text,text,text,integer)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_live_batting_top(date,text,text,text,integer) TO authenticated;
COMMIT;
