-- PF106-I: authenticated facade for tested private H hit correction.
-- Candidate only: do not execute without explicit authorization.
BEGIN;
SET LOCAL lock_timeout='5s';
DO $deps$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106h_apply_force_hit_to_fc(uuid,bigint,integer,integer,boolean,boolean,boolean,boolean)'::regprocedure) IS DISTINCT FROM 'a9af676316904287c718241460880a90'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106h_undo_force_hit_to_fc(uuid,bigint)'::regprocedure) IS DISTINCT FROM '76ec194eb37cf7eb0ded697f10bb1aff'
 THEN RAISE EXCEPTION 'PF106I_DEPENDENCY_DRIFT'; END IF;
END $deps$;
CREATE FUNCTION public.swl_v59_apply_hit_to_fc_appeal(
 p_game_id uuid,p_expected_version bigint,p_source integer,p_base integer,
 p_base_force_confirmed boolean,p_window_confirmed boolean,p_review_hit_to_fc boolean,p_review_other_unchanged boolean)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $body$
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'PF106I_AUTH_REQUIRED' USING ERRCODE='42501'; END IF;
 RETURN swl_private.pf106h_apply_force_hit_to_fc(p_game_id,p_expected_version,p_source,p_base,
   p_base_force_confirmed,p_window_confirmed,p_review_hit_to_fc,p_review_other_unchanged);
END;
$body$;
CREATE FUNCTION public.swl_v59_undo_hit_to_fc_appeal(p_game_id uuid,p_expected_version bigint)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $body$
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'PF106I_AUTH_REQUIRED' USING ERRCODE='42501'; END IF;
 RETURN swl_private.pf106h_undo_force_hit_to_fc(p_game_id,p_expected_version);
END;
$body$;
REVOKE ALL ON FUNCTION public.swl_v59_apply_hit_to_fc_appeal(uuid,bigint,integer,integer,boolean,boolean,boolean,boolean) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.swl_v59_undo_hit_to_fc_appeal(uuid,bigint) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_apply_hit_to_fc_appeal(uuid,bigint,integer,integer,boolean,boolean,boolean,boolean) TO authenticated;
GRANT EXECUTE ON FUNCTION public.swl_v59_undo_hit_to_fc_appeal(uuid,bigint) TO authenticated;
COMMIT;
