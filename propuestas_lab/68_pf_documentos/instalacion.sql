BEGIN;
SET LOCAL lock_timeout='5s';
CREATE TABLE swl_private.pf_identity_document (
  player_id uuid PRIMARY KEY REFERENCES public.players(id),
  kind text NOT NULL CHECK (kind IN ('cedula','pasaporte','otro')),
  encrypted_number bytea NOT NULL,
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE swl_private.pf_identity_document ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf_identity_document FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.swl_pf_my_identity_document(
  p_action text, p_kind text DEFAULT NULL, p_number text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $doc$
DECLARE
  player uuid;
  secret_key text;
  document_number text := btrim(coalesce(p_number,''));
BEGIN
  SELECT i.player_id INTO player FROM swl_private.player_identity i
  WHERE i.account_id=auth.uid() FOR SHARE;
  IF player IS NULL THEN RAISE EXCEPTION 'PF_DOCUMENT_ACCESS' USING ERRCODE='42501'; END IF;
  CASE p_action
    WHEN 'status' THEN NULL;
    WHEN 'remove' THEN
      DELETE FROM swl_private.pf_identity_document d WHERE d.player_id=player;
    WHEN 'save' THEN
      IF p_kind IS NULL OR p_kind NOT IN ('cedula','pasaporte','otro')
        OR document_number !~ '^[[:alnum:]][[:alnum:] -]{2,39}$'
      THEN RAISE EXCEPTION 'PF_DOCUMENT_INVALID' USING ERRCODE='22023'; END IF;
      SELECT decrypted_secret INTO STRICT secret_key
      FROM vault.decrypted_secrets WHERE name='swl_pf_document_key';
      IF char_length(secret_key)<32 THEN RAISE EXCEPTION 'PF_DOCUMENT_KEY_INVALID'; END IF;
      INSERT INTO swl_private.pf_identity_document(player_id,kind,encrypted_number)
      VALUES(player,p_kind,extensions.pgp_sym_encrypt(document_number,secret_key,'cipher-algo=aes256'))
      ON CONFLICT(player_id) DO UPDATE SET kind=EXCLUDED.kind,
        encrypted_number=EXCLUDED.encrypted_number,updated_at=now();
    ELSE RAISE EXCEPTION 'PF_DOCUMENT_INVALID' USING ERRCODE='22023';
  END CASE;
  RETURN coalesce((SELECT jsonb_build_object('registered',true,'kind',d.kind)
    FROM swl_private.pf_identity_document d WHERE d.player_id=player),
    '{"registered":false}'::jsonb);
EXCEPTION
  WHEN no_data_found OR too_many_rows THEN
    RAISE EXCEPTION 'PF_DOCUMENT_STORAGE_UNAVAILABLE';
END
$doc$;
REVOKE ALL ON FUNCTION public.swl_pf_my_identity_document(text,text,text)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf_my_identity_document(text,text,text)
  TO authenticated;
COMMIT;
