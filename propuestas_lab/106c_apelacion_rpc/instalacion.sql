-- PF106-C: wrapper candidate only. Do NOT execute without separate authorization.
BEGIN;
SET LOCAL lock_timeout='5s';
DO $deps$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106_apply_fourth_out(uuid,bigint,integer,integer,text,boolean,boolean)'::regprocedure) IS DISTINCT FROM 'f1ce8389404c6c0b0e771179866342e3'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106_undo_fourth_out(uuid,bigint)'::regprocedure) IS DISTINCT FROM 'd394df2d3292423aa2154b2e68c6c613'
 THEN RAISE EXCEPTION 'PF106C_DEPENDENCY_DRIFT'; END IF;
END $deps$;

CREATE FUNCTION public.swl_v59_apply_fourth_out_appeal(
 p_game_id uuid,p_expected_version bigint,p_source integer,p_base integer,
 p_kind text,p_window_confirmed boolean,p_review_unchanged boolean)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $body$
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'PF106C_AUTH_REQUIRED' USING ERRCODE='42501'; END IF;
 -- Private implementation independently locks game and checks original actor,
 -- active manager, roster authorization, version, half, window, CL and review.
 RETURN swl_private.pf106_apply_fourth_out(p_game_id,p_expected_version,p_source,p_base,
   p_kind,p_window_confirmed,p_review_unchanged);
END;
$body$;

CREATE FUNCTION public.swl_v59_undo_fourth_out_appeal(p_game_id uuid,p_expected_version bigint)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $body$
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'PF106C_AUTH_REQUIRED' USING ERRCODE='42501'; END IF;
 RETURN swl_private.pf106_undo_fourth_out(p_game_id,p_expected_version);
END;
$body$;
REVOKE ALL ON FUNCTION public.swl_v59_apply_fourth_out_appeal(uuid,bigint,integer,integer,text,boolean,boolean) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.swl_v59_undo_fourth_out_appeal(uuid,bigint) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_apply_fourth_out_appeal(uuid,bigint,integer,integer,text,boolean,boolean) TO authenticated;
GRANT EXECUTE ON FUNCTION public.swl_v59_undo_fourth_out_appeal(uuid,bigint) TO authenticated;
COMMIT;
