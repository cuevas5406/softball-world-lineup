-- PF106-K candidate, atomic appeal with reassigned defensive credits, no SQL execution without authorization.
BEGIN;
SET LOCAL lock_timeout='5s';
DO $deps$
BEGIN
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106_apply_fourth_out(uuid,bigint,integer,integer,text,boolean,boolean)'::regprocedure) IS DISTINCT FROM '3a9919236d8215cb002b046994897ab9' THEN RAISE EXCEPTION 'PF106J_DEPENDENCY_DRIFT'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106d_apply_sf_to_ab(uuid,bigint,integer,integer,text,boolean,boolean,boolean)'::regprocedure) IS DISTINCT FROM 'a4c1e13e6927b5273a4ee220863c667e' THEN RAISE EXCEPTION 'PF106J_DEPENDENCY_DRIFT'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106f_apply_force_fc(uuid,bigint,integer,integer,boolean,boolean,boolean)'::regprocedure) IS DISTINCT FROM '0ac0d9221bcbe37100df233603693534' THEN RAISE EXCEPTION 'PF106J_DEPENDENCY_DRIFT'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106h_apply_force_hit_to_fc(uuid,bigint,integer,integer,boolean,boolean,boolean,boolean)'::regprocedure) IS DISTINCT FROM '31a5e990ca1d096ee2c20884c5b7c66a' THEN RAISE EXCEPTION 'PF106J_DEPENDENCY_DRIFT'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106_undo_fourth_out(uuid,bigint)'::regprocedure) IS DISTINCT FROM 'd394df2d3292423aa2154b2e68c6c613' THEN RAISE EXCEPTION 'PF106K_DEPENDENCY_DRIFT'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106h_undo_force_hit_to_fc(uuid,bigint)'::regprocedure) IS DISTINCT FROM '76ec194eb37cf7eb0ded697f10bb1aff' THEN RAISE EXCEPTION 'PF106K_DEPENDENCY_DRIFT'; END IF;
END $deps$;
CREATE FUNCTION swl_private.pf106k_restore_defense(p_game uuid,p_marker public.swl_game_events)
RETURNS void LANGUAGE plpgsql SET search_path='' AS $body$
DECLARE original public.swl_game_events%ROWTYPE; audit jsonb; stored jsonb;
BEGIN
 audit:=p_marker.event_data->'appeal_defense_review';
 IF p_marker.game_id IS DISTINCT FROM p_game OR p_marker.event_type IS DISTINCT FROM 'BASE_APPEAL'
 OR jsonb_typeof(audit) IS DISTINCT FROM 'object' OR audit->'confirmed' IS DISTINCT FROM 'true'::jsonb
 OR jsonb_typeof(audit->'before') IS DISTINCT FROM 'array' OR jsonb_typeof(audit->'after') IS DISTINCT FROM 'array'
 THEN RAISE EXCEPTION 'PF106K_BAD_AUDIT'; END IF;
 SELECT * INTO STRICT original FROM public.swl_game_events
 WHERE game_id=p_game AND version=p_marker.version-1;
 IF original.event_type IS DISTINCT FROM 'COMPOUND_OUT'
 OR original.version::text IS DISTINCT FROM p_marker.event_data->>'appeal_original_version'
 OR original.id::text IS DISTINCT FROM audit->>'event_id'
 THEN RAISE EXCEPTION 'PF106K_BAD_AUDIT'; END IF;
 SELECT credits INTO STRICT stored FROM swl_private.v59_fielding_event WHERE event_id=original.id FOR UPDATE;
 IF stored IS DISTINCT FROM audit->'after' THEN RAISE EXCEPTION 'PF106K_DEFENSE_DRIFT'; END IF;
 UPDATE swl_private.v59_fielding_event SET credits=audit->'before' WHERE event_id=original.id;
END;
$body$;
REVOKE ALL ON FUNCTION swl_private.pf106k_restore_defense(uuid,public.swl_game_events) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION swl_private.pf106_undo_fourth_out(p_game_id uuid,p_expected_version bigint)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $body$
DECLARE g public.swl_live_games%ROWTYPE; m public.swl_game_events%ROWTYPE; actor uuid:=auth.uid(); saved jsonb; actual_score jsonb;
BEGIN
 SELECT * INTO STRICT g FROM public.swl_live_games WHERE id=p_game_id FOR UPDATE;
 IF g.version IS DISTINCT FROM p_expected_version OR g.status IS DISTINCT FROM 'IN_PROGRESS'
 OR coalesce(g.swl_home_signed,false) OR coalesce(g.swl_away_signed,false)
 OR g.swl_cancel_requested_by IS NOT NULL OR g.swl_finish_requested_by IS NOT NULL OR g.swl_knockout_pending IS NOT NULL
 THEN RAISE EXCEPTION 'PF106B_UNDO_STALE'; END IF;
 SELECT * INTO STRICT m FROM public.swl_game_events WHERE game_id=g.id AND version=g.version;
 IF m.event_type IS DISTINCT FROM 'BASE_APPEAL' THEN RAISE EXCEPTION 'PF106B_UNDO_NOT_APPEAL'; END IF;
 IF actor IS NULL OR actor IS DISTINCT FROM m.actor_id
 OR actor IS DISTINCT FROM (CASE WHEN m.is_top THEN g.away_manager_id ELSE g.home_manager_id END)
 OR public.swl_can_manage_roster(m.batting_team_id) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'PF106B_UNDO_NOT_ALLOWED' USING ERRCODE='42501'; END IF;
 saved:=m.event_data->'score_before';
 actual_score:=jsonb_build_object('home_runs',g.home_runs,'away_runs',g.away_runs,'home_innings',g.home_innings,'away_innings',g.away_innings);
 IF jsonb_typeof(saved) IS DISTINCT FROM 'object' OR actual_score IS DISTINCT FROM m.event_data->'score_after'
 THEN RAISE EXCEPTION 'PF106B_UNDO_SCORE_DRIFT'; END IF;
 IF m.event_data ? 'appeal_defense_review' THEN
   PERFORM swl_private.pf106k_restore_defense(g.id,m);
 END IF;
 UPDATE public.swl_live_games SET home_runs=(saved->>'home_runs')::int,away_runs=(saved->>'away_runs')::int,
 home_innings=saved->'home_innings',away_innings=saved->'away_innings',version=g.version+1,updated_at=now() WHERE id=g.id;
 INSERT INTO public.swl_game_events(game_id,actor_id,batting_team_id,inning,is_top,event_type,event_data,version)
 VALUES(g.id,actor,m.batting_team_id,m.inning,m.is_top,'UNDO_APPEAL',jsonb_build_object(
 'appeal_original_version',m.event_data->'appeal_original_version','appeal_applied_version',m.version,
 'appeal_removed_runs',m.event_data->'appeal_removed_runs','appeal_kind',m.event_data->'appeal_kind'),g.version+1);
 RETURN jsonb_build_object('id',g.id,'version',g.version+1,'action','UNDO_APPEAL','score',saved);
END;
$body$;

CREATE OR REPLACE FUNCTION swl_private.pf106h_undo_force_hit_to_fc(p_game_id uuid,p_expected_version bigint)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $body$
DECLARE g public.swl_live_games%ROWTYPE; m public.swl_game_events%ROWTYPE; actor uuid:=auth.uid(); saved jsonb; actual_score jsonb; original_version bigint;
 p public.swl_v56_pitching_events%ROWTYPE; restored public.swl_v56_pitching_events%ROWTYPE;
BEGIN
 SELECT * INTO STRICT g FROM public.swl_live_games WHERE id=p_game_id FOR UPDATE;
 IF g.version IS DISTINCT FROM p_expected_version OR g.status IS DISTINCT FROM 'IN_PROGRESS'
 OR coalesce(g.swl_home_signed,false) OR coalesce(g.swl_away_signed,false)
 OR g.swl_cancel_requested_by IS NOT NULL OR g.swl_finish_requested_by IS NOT NULL OR g.swl_knockout_pending IS NOT NULL
 THEN RAISE EXCEPTION 'PF106B_UNDO_STALE'; END IF;
 SELECT * INTO STRICT m FROM public.swl_game_events WHERE game_id=g.id AND version=g.version;
 IF m.event_type IS DISTINCT FROM 'BASE_APPEAL' OR m.event_data->>'appeal_classification' IS DISTINCT FROM 'HIT_TO_FC' THEN RAISE EXCEPTION 'PF106B_UNDO_NOT_APPEAL'; END IF;
 IF actor IS NULL OR actor IS DISTINCT FROM m.actor_id
 OR actor IS DISTINCT FROM (CASE WHEN m.is_top THEN g.away_manager_id ELSE g.home_manager_id END)
 OR public.swl_can_manage_roster(m.batting_team_id) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'PF106B_UNDO_NOT_ALLOWED' USING ERRCODE='42501'; END IF;
 saved:=m.event_data->'score_before';
 actual_score:=jsonb_build_object('home_runs',g.home_runs,'away_runs',g.away_runs,'home_innings',g.home_innings,'away_innings',g.away_innings,'home_hits',g.home_hits,'away_hits',g.away_hits);
 IF jsonb_typeof(saved) IS DISTINCT FROM 'object' OR actual_score IS DISTINCT FROM m.event_data->'score_after'
 THEN RAISE EXCEPTION 'PF106B_UNDO_SCORE_DRIFT'; END IF;
 original_version:=(m.event_data->>'appeal_original_version')::bigint;
 IF original_version IS DISTINCT FROM m.version-1 THEN RAISE EXCEPTION 'PF106H_UNDO_ORIGINAL'; END IF;
 SELECT * INTO STRICT p FROM public.swl_v56_pitching_events WHERE game_id=g.id AND version=original_version FOR UPDATE;
 IF to_jsonb(p) IS DISTINCT FROM m.event_data->'pitch_after' OR p.hits IS DISTINCT FROM 0 OR
  m.event_data->'pitch_before'->'hits' IS DISTINCT FROM '1'::jsonb
 THEN RAISE EXCEPTION 'PF106H_UNDO_PITCH_DRIFT'; END IF;
 UPDATE public.swl_v56_pitching_events SET hits=1 WHERE game_id=g.id AND version=original_version RETURNING * INTO STRICT restored;
 IF to_jsonb(restored) IS DISTINCT FROM m.event_data->'pitch_before' THEN RAISE EXCEPTION 'PF106H_UNDO_PITCH_SIDE_EFFECT'; END IF;
 IF m.event_data ? 'appeal_defense_review' THEN
   PERFORM swl_private.pf106k_restore_defense(g.id,m);
 END IF;
 UPDATE public.swl_live_games SET home_runs=(saved->>'home_runs')::int,away_runs=(saved->>'away_runs')::int,
 home_innings=saved->'home_innings',away_innings=saved->'away_innings',home_hits=(saved->>'home_hits')::int,away_hits=(saved->>'away_hits')::int,version=g.version+1,updated_at=now() WHERE id=g.id;
 INSERT INTO public.swl_game_events(game_id,actor_id,batting_team_id,inning,is_top,event_type,event_data,version)
 VALUES(g.id,actor,m.batting_team_id,m.inning,m.is_top,'UNDO_APPEAL',jsonb_build_object(
 'appeal_original_version',m.event_data->'appeal_original_version','appeal_applied_version',m.version,
 'appeal_removed_runs',m.event_data->'appeal_removed_runs','appeal_kind',m.event_data->'appeal_kind','appeal_classification','HIT_TO_FC'),g.version+1);
 RETURN jsonb_build_object('id',g.id,'version',g.version+1,'action','UNDO_APPEAL','score',saved);
END;
$body$;
CREATE FUNCTION public.swl_v59_apply_reviewed_defense_appeal(
 p_game_id uuid,p_expected_version bigint,p_mode text,p_source integer,p_base integer,p_kind text,
 p_window_confirmed boolean,p_force_confirmed boolean,p_classification_confirmed boolean,
 p_review_confirmed boolean,p_credits jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $body$
DECLARE
 g public.swl_live_games%ROWTYPE; e public.swl_game_events%ROWTYPE; m public.swl_game_events%ROWTYPE;
 defense public.swl_game_lineups%ROWTYPE; actor uuid:=auth.uid(); old_credits jsonb;
 canonical jsonb:='[]'; c jsonb; v_player_id uuid; pos text; po integer; er integer; a boolean;
 seen uuid[]:=ARRAY[]::uuid[]; outs_total integer:=0; errors_total integer:=0;
 expected_outs integer; expected_errors integer; original_errors integer; result jsonb;
BEGIN
 IF actor IS NULL OR p_review_confirmed IS DISTINCT FROM true
 OR p_mode IS NULL OR p_mode NOT IN ('ORDINARY','SF_TO_AB','FORCE_FC','HIT_TO_FC')
 OR p_force_confirmed IS DISTINCT FROM (p_mode IN ('FORCE_FC','HIT_TO_FC'))
 OR p_classification_confirmed IS DISTINCT FROM (p_mode IN ('SF_TO_AB','HIT_TO_FC'))
 OR (p_mode IN ('FORCE_FC','HIT_TO_FC') AND p_kind IS DISTINCT FROM 'MISSED_BASE')
 THEN RAISE EXCEPTION 'PF106K_REVIEW_REQUIRED' USING ERRCODE='42501'; END IF;
 SELECT lg.* INTO STRICT g FROM public.swl_live_games lg WHERE lg.id=p_game_id FOR UPDATE;
 IF g.version IS DISTINCT FROM p_expected_version THEN RAISE EXCEPTION 'PF106B_STALE'; END IF;
 SELECT ev.* INTO STRICT e FROM public.swl_game_events ev WHERE ev.game_id=g.id AND ev.version=g.version;
 IF e.event_type IS DISTINCT FROM 'COMPOUND_OUT' THEN RAISE EXCEPTION 'PF106B_ORIGINAL_REQUIRED'; END IF;
 IF actor IS DISTINCT FROM e.actor_id
 OR actor IS DISTINCT FROM (CASE WHEN e.is_top THEN g.away_manager_id ELSE g.home_manager_id END)
 OR public.swl_can_manage_roster(e.batting_team_id) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'PF106B_NOT_ORIGINAL_SCORER' USING ERRCODE='42501'; END IF;
 IF jsonb_typeof(p_credits) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'PF106K_CREDITS_INVALID'; END IF;
 IF jsonb_array_length(p_credits) NOT BETWEEN 1 AND 10 THEN RAISE EXCEPTION 'PF106K_CREDITS_INVALID'; END IF;
 SELECT fe.credits INTO STRICT old_credits FROM swl_private.v59_fielding_event fe WHERE fe.event_id=e.id FOR UPDATE;
 IF jsonb_typeof(old_credits) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'PF106K_ORIGINAL_CREDITS_REQUIRED'; END IF;
 IF jsonb_array_length(old_credits) NOT BETWEEN 1 AND 10 THEN RAISE EXCEPTION 'PF106K_ORIGINAL_CREDITS_REQUIRED'; END IF;
 expected_outs:=(e.event_data->>'outs_added')::int;
 expected_errors:=CASE WHEN e.event_data->>'play_kind'='MIXED_BATTED' THEN (e.event_data->>'errors_added')::int ELSE 0 END;
 IF expected_outs IS NULL OR expected_outs NOT BETWEEN 1 AND 3 OR expected_errors IS NULL OR expected_errors NOT BETWEEN 0 AND 1
 THEN RAISE EXCEPTION 'PF106K_CREDITS_INVALID'; END IF;
 SELECT sum((x->>'errors')::int) INTO original_errors FROM jsonb_array_elements(old_credits) x;
 IF original_errors IS DISTINCT FROM expected_errors THEN RAISE EXCEPTION 'PF106K_ERROR_TOTAL_CHANGED'; END IF;
 SELECT l.* INTO STRICT defense FROM public.swl_game_lineups l WHERE l.game_id=g.id
 AND l.team_id=CASE WHEN e.is_top THEN g.home_team_id ELSE g.away_team_id END FOR SHARE;
 FOR c IN SELECT value FROM jsonb_array_elements(p_credits) LOOP
   IF jsonb_typeof(c) IS DISTINCT FROM 'object'
    OR NOT(c ?& ARRAY['player_id','position','putouts','assist','errors'])
    OR (c-ARRAY['player_id','position','putouts','assist','errors'])<>'{}'::jsonb
    OR coalesce(c->>'player_id','') !~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
    OR jsonb_typeof(c->'putouts') IS DISTINCT FROM 'number'
    OR coalesce(c->>'putouts','') !~ '^[0-3]$'
    OR jsonb_typeof(c->'assist') IS DISTINCT FROM 'boolean'
    OR c->'errors' NOT IN ('0'::jsonb,'1'::jsonb)
   THEN RAISE EXCEPTION 'PF106K_CREDITS_INVALID'; END IF;
   v_player_id:=(c->>'player_id')::uuid; pos:=c->>'position'; po:=(c->>'putouts')::int;
   er:=(c->>'errors')::int; a:=(c->>'assist')::boolean;
   IF v_player_id=ANY(seen) OR pos IS NULL OR pos NOT IN ('P','C','1B','2B','3B','SS','LF','CF','RF','SF')
   OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(old_credits) o WHERE o->>'player_id'=v_player_id::text AND o->>'position'=pos)
   OR (CASE WHEN pos='P' THEN defense.pitcher_id IS DISTINCT FROM v_player_id OR e.event_data->>'pitcher_id' IS DISTINCT FROM v_player_id::text
        ELSE defense.defensive_positions->>v_player_id::text IS DISTINCT FROM pos END)
   THEN RAISE EXCEPTION 'PF106K_FIELDER_NOT_PROVEN'; END IF;
   IF (po=0 AND er>0 AND a) OR (po=0 AND er=0 AND NOT a) THEN RAISE EXCEPTION 'PF106K_CREDITS_INVALID'; END IF;
   seen:=array_append(seen,v_player_id); outs_total:=outs_total+po; errors_total:=errors_total+er;
   canonical:=canonical||jsonb_build_array(jsonb_build_object('player_id',v_player_id,'position',pos,'putouts',po,'assist',a,'errors',er,'reviewed',true));
 END LOOP;
 IF outs_total IS DISTINCT FROM expected_outs THEN RAISE EXCEPTION 'PF106K_OUT_TOTAL_CHANGED'; END IF;
 IF errors_total IS DISTINCT FROM expected_errors THEN RAISE EXCEPTION 'PF106K_ERROR_TOTAL_CHANGED'; END IF;
 -- The original helpers check decision, actor, snapshot, CL scope and
 -- non-defensive scoring. This wrapper explicitly reviews defense atomically.
 CASE p_mode
 WHEN 'ORDINARY' THEN result:=swl_private.pf106_apply_fourth_out(g.id,g.version,p_source,p_base,p_kind,p_window_confirmed,true);
 WHEN 'SF_TO_AB' THEN result:=swl_private.pf106d_apply_sf_to_ab(g.id,g.version,p_source,p_base,p_kind,p_window_confirmed,true,true);
 WHEN 'FORCE_FC' THEN result:=swl_private.pf106f_apply_force_fc(g.id,g.version,p_source,p_base,true,p_window_confirmed,true);
 WHEN 'HIT_TO_FC' THEN result:=swl_private.pf106h_apply_force_hit_to_fc(g.id,g.version,p_source,p_base,true,p_window_confirmed,true,true);
 END CASE;
 SELECT ev.* INTO STRICT m FROM public.swl_game_events ev WHERE ev.game_id=g.id AND ev.version=g.version+1 FOR UPDATE;
 IF m.event_type IS DISTINCT FROM 'BASE_APPEAL' OR m.actor_id IS DISTINCT FROM actor OR jsonb_typeof(m.event_data->'score_overlay') IS DISTINCT FROM 'object'
 THEN RAISE EXCEPTION 'PF106K_APPEAL_MISMATCH'; END IF;
 UPDATE swl_private.v59_fielding_event fe SET credits=canonical WHERE fe.event_id=e.id;
 -- Only augment the marker just created within this transaction. Original
 -- sports event remains immutable. The old route is no longer certified.
 UPDATE public.swl_game_events ev SET event_data=m.event_data ||
   jsonb_build_object('appeal_defense_review',jsonb_build_object('event_id',e.id,'confirmed',true,'before',old_credits,'after',canonical),
     'score_overlay',(m.event_data->'score_overlay')||jsonb_build_object('swl_fielding_route',NULL))
 WHERE ev.id=m.id;
 RETURN result;
END;
$body$;
REVOKE ALL ON FUNCTION public.swl_v59_apply_reviewed_defense_appeal(uuid,bigint,text,integer,integer,text,boolean,boolean,boolean,boolean,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_apply_reviewed_defense_appeal(uuid,bigint,text,integer,integer,text,boolean,boolean,boolean,boolean,jsonb) TO authenticated;

DO $verify$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106_undo_fourth_out(uuid,bigint)'::regprocedure) IS DISTINCT FROM 'f8cca1e4821433c12724c600d667d538' THEN RAISE EXCEPTION 'PF106K_DEPENDENCY_DRIFT'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106h_undo_force_hit_to_fc(uuid,bigint)'::regprocedure) IS DISTINCT FROM '0a1ae131c889fc15cc2cebe198caeb1a' THEN RAISE EXCEPTION 'PF106K_DEPENDENCY_DRIFT'; END IF;
END $verify$;
COMMIT;
