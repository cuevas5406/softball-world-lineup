-- PF106-E: authenticated facade for the tested SF->AB subset only.
-- Do not execute without separate authorization.
BEGIN;
SET LOCAL lock_timeout='5s';
DO $deps$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106d_apply_sf_to_ab(uuid,bigint,integer,integer,text,boolean,boolean,boolean)'::regprocedure) IS DISTINCT FROM 'ebbabfd4ea2ec0f0a0548e816cfbb9b7'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106_undo_fourth_out(uuid,bigint)'::regprocedure) IS DISTINCT FROM 'd394df2d3292423aa2154b2e68c6c613'
 THEN RAISE EXCEPTION 'PF106E_DEPENDENCY_DRIFT'; END IF;
END $deps$;
CREATE FUNCTION public.swl_v59_apply_sf_to_ab_appeal(
 p_game_id uuid,p_expected_version bigint,p_source integer,p_base integer,
 p_kind text,p_window_confirmed boolean,p_review_sf_to_ab boolean,p_review_other_unchanged boolean)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $body$
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'PF106E_AUTH_REQUIRED' USING ERRCODE='42501'; END IF;
 RETURN swl_private.pf106d_apply_sf_to_ab(p_game_id,p_expected_version,p_source,p_base,p_kind,
   p_window_confirmed,p_review_sf_to_ab,p_review_other_unchanged);
END;
$body$;
REVOKE ALL ON FUNCTION public.swl_v59_apply_sf_to_ab_appeal(uuid,bigint,integer,integer,text,boolean,boolean,boolean) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_apply_sf_to_ab_appeal(uuid,bigint,integer,integer,text,boolean,boolean,boolean) TO authenticated;
COMMIT;
