BEGIN;
SET LOCAL lock_timeout='5s';
CREATE FUNCTION public.swl_pf_register_public_player(
  p_team_id uuid, p_request_id uuid, p_first_name text, p_last_name text,
  p_jersey_number text, p_primary_position text, p_secondary_position text,
  p_photo_url text, p_adult_verified boolean, p_consent_verified boolean,
  p_reference text
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $registration$
DECLARE
  registered jsonb;
  player uuid;
  publication text;
BEGIN
  IF p_adult_verified IS NOT TRUE OR p_consent_verified IS NOT TRUE
      OR coalesce(p_reference,'') !~ '^AUT-[A-Z2-9]{8,24}$' THEN
    RAISE EXCEPTION 'PF_PUBLICATION_EVIDENCE' USING ERRCODE='22023';
  END IF;
  registered := public.swl_pf_register_and_sign(
    p_team_id,p_request_id,p_first_name,p_last_name,p_jersey_number,
    p_primary_position,p_secondary_position,p_photo_url);
  player := (registered->>'player_id')::uuid;
  publication := public.swl_pf_publication('status',player,p_team_id);
  IF publication='pending' THEN
    publication := public.swl_pf_publication('authorize',player,p_team_id,
      p_adult_verified,p_consent_verified,p_reference);
  END IF;
  RETURN registered || jsonb_build_object('publication',publication);
END
$registration$;
REVOKE ALL ON FUNCTION public.swl_pf_register_public_player(
  uuid,uuid,text,text,text,text,text,text,boolean,boolean,text)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf_register_public_player(
  uuid,uuid,text,text,text,text,text,text,boolean,boolean,text)
  TO authenticated;
COMMIT;
