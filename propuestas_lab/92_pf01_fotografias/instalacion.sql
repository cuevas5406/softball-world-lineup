BEGIN;
SET LOCAL lock_timeout='5s';
CREATE TABLE IF NOT EXISTS swl_private.pf92_retired_player_photo (
  path text PRIMARY KEY,
  account_id uuid NOT NULL,
  retired_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
ALTER TABLE swl_private.pf92_retired_player_photo ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf92_retired_player_photo FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION swl_private.pf92_photo_guard() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $guard$
BEGIN
  IF EXISTS(SELECT FROM swl_private.pf92_retired_player_photo r WHERE r.path=NEW.photo_path)
  THEN RAISE EXCEPTION 'PF_PHOTO_RETIRED' USING ERRCODE='22023'; END IF;
  RETURN NEW;
END
$guard$;
REVOKE ALL ON FUNCTION swl_private.pf92_photo_guard() FROM PUBLIC,anon,authenticated,service_role;
DROP TRIGGER IF EXISTS swl_pf92_photo_guard ON swl_private.player_identity;
CREATE TRIGGER swl_pf92_photo_guard BEFORE INSERT OR UPDATE OF photo_path
ON swl_private.player_identity FOR EACH ROW EXECUTE FUNCTION swl_private.pf92_photo_guard();

CREATE FUNCTION swl_private.pf92_can_delete_player_photo(p_path text) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $allow$
  SELECT swl_private.can_store_player_photo(p_path) AND EXISTS (
    SELECT FROM swl_private.pf92_retired_player_photo
    WHERE path=p_path AND account_id=auth.uid()
  ) AND NOT EXISTS (
    SELECT FROM swl_private.v59_fan_adult_authorization
    WHERE strpos(approved_photo_url,'/swl-player-photos/'||p_path)>0
  );
$allow$;
REVOKE ALL ON FUNCTION swl_private.pf92_can_delete_player_photo(text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION swl_private.pf92_can_delete_player_photo(text) TO authenticated;
CREATE POLICY swl_pf92_delete_player_photo ON storage.objects FOR DELETE TO authenticated
USING (bucket_id='swl-player-photos' AND swl_private.pf92_can_delete_player_photo(name));

CREATE FUNCTION public.swl_pf_replace_my_player_photo(p_expected text,p_photo_path text)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $photo$
DECLARE actor uuid := auth.uid(); previous text;
BEGIN
  IF actor IS NULL THEN RAISE EXCEPTION 'PF_PHOTO_ACCESS' USING ERRCODE='42501'; END IF;
  SELECT photo_path INTO previous FROM swl_private.player_identity WHERE account_id=actor FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'PF_PHOTO_ACCESS' USING ERRCODE='42501'; END IF;
  IF previous IS DISTINCT FROM p_expected
  THEN RAISE EXCEPTION 'PF_PHOTO_CHANGED' USING ERRCODE='22023'; END IF;
  IF p_photo_path IS NULL OR p_photo_path IS NOT DISTINCT FROM previous
  THEN RAISE EXCEPTION 'PF_PHOTO_INVALID' USING ERRCODE='22023'; END IF;
  PERFORM public.swl_v57_update_my_player(NULL,p_photo_path);
  IF previous IS NOT NULL AND swl_private.can_store_player_photo(previous) THEN
    INSERT INTO swl_private.pf92_retired_player_photo(path,account_id) VALUES(previous,actor);
    RETURN previous;
  END IF;
  RETURN NULL;
END
$photo$;
REVOKE ALL ON FUNCTION public.swl_pf_replace_my_player_photo(text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf_replace_my_player_photo(text,text) TO authenticated;
COMMIT;
