-- CANDIDATA. No ejecutar en LAB ni producción antes del ensayo autorizado.
-- Un cambio de foto del titular actualiza el retrato privado y su proyección deportiva
-- dentro de una sola transacción. La aplicación usa los mismos píxeles en ambas rutas.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='60s';
DO $pre$
BEGIN
 IF to_regprocedure('public.swl_pf_replace_my_player_photo(text,text)') IS NULL
 OR to_regprocedure('public.swl_v59_set_my_sports_photo(text,text)') IS NULL
 OR to_regclass('swl_private.v59_sports_photo') IS NULL
 THEN RAISE EXCEPTION 'SWL_UNIFIED_PHOTO_DEPENDENCIES'; END IF;
END $pre$;
-- Un cliente anterior puede cambiar su retrato privado, pero nunca conservar una
-- proyección deportiva obsoleta. El mismo bloqueo de fila serializa ambos flujos.
CREATE FUNCTION swl_private.v59_unified_photo_invalidate() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $invalidate$
BEGIN
 IF NEW.photo_path IS DISTINCT FROM OLD.photo_path THEN
  DELETE FROM swl_private.v59_sports_photo WHERE player_id=NEW.player_id;
 END IF;
 RETURN NEW;
END $invalidate$;
REVOKE ALL ON FUNCTION swl_private.v59_unified_photo_invalidate() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER swl_v59_unified_photo_invalidate
 AFTER UPDATE OF photo_path ON swl_private.player_identity
 FOR EACH ROW EXECUTE FUNCTION swl_private.v59_unified_photo_invalidate();
-- A partir de la instalación, la RPC antigua ya no permite una publicación
-- independiente por clientes. Su ejecución por la RPC unificada sigue vigente.
REVOKE EXECUTE ON FUNCTION public.swl_v59_set_my_sports_photo(text,text) FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION public.swl_v59_set_my_unified_photo(
 p_expected_profile text,p_profile_path text,p_expected_sports text,p_sports_path text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_player uuid; v_profile text; v_sports text;
BEGIN
 SELECT i.player_id,i.photo_path INTO v_player,v_profile
 FROM swl_private.player_identity i WHERE i.account_id=auth.uid() FOR UPDATE;
 IF v_player IS NULL THEN RAISE EXCEPTION 'SWL_UNIFIED_PHOTO_ACCESS' USING ERRCODE='42501'; END IF;
 SELECT s.object_path INTO v_sports FROM swl_private.v59_sports_photo s WHERE s.player_id=v_player;
 IF v_profile IS DISTINCT FROM p_expected_profile OR v_sports IS DISTINCT FROM p_expected_sports THEN
  RAISE EXCEPTION 'SWL_UNIFIED_PHOTO_CONFLICT' USING ERRCODE='40001'; END IF;
 -- Si hay nueva autorización, las dos referencias deben cambiar juntas.
 IF p_sports_path IS NOT NULL AND
   ((p_profile_path IS DISTINCT FROM v_profile) <> (p_sports_path IS DISTINCT FROM v_sports)
    OR p_profile_path IS NULL) THEN
  RAISE EXCEPTION 'SWL_UNIFIED_PHOTO_PAIR_REQUIRED' USING ERRCODE='22023'; END IF;
 IF p_profile_path IS DISTINCT FROM v_profile THEN
  IF p_profile_path IS NULL THEN RAISE EXCEPTION 'SWL_UNIFIED_PHOTO_PROFILE_REQUIRED' USING ERRCODE='42501'; END IF;
  -- Reutiliza la autorización, CAS y custodia ya instalados de la foto privada.
  PERFORM public.swl_pf_replace_my_player_photo(p_expected_profile,p_profile_path);
  -- El trigger elimina la autorización anterior dentro de esta misma transacción.
  v_sports := NULL;
 END IF;
 -- Reutiliza el consentimiento y los controles de acceso de la proyección deportiva.
 IF p_sports_path IS DISTINCT FROM v_sports THEN
  PERFORM public.swl_v59_set_my_sports_photo(v_sports,p_sports_path);
 END IF;
 SELECT i.photo_path INTO v_profile FROM swl_private.player_identity i WHERE i.account_id=auth.uid();
 SELECT s.object_path INTO v_sports FROM swl_private.v59_sports_photo s WHERE s.player_id=v_player;
 IF v_profile IS DISTINCT FROM p_profile_path OR v_sports IS DISTINCT FROM p_sports_path THEN
  RAISE EXCEPTION 'SWL_UNIFIED_PHOTO_POSTCONDITION'; END IF;
 RETURN jsonb_build_object('player_id',v_player,'profile_path',v_profile,'object_path',v_sports);
END $$;
REVOKE ALL ON FUNCTION public.swl_v59_set_my_unified_photo(text,text,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_set_my_unified_photo(text,text,text,text) TO authenticated;
COMMIT;
