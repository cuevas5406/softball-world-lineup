-- CANDIDATA: no ejecutar sin autorización. Conserva las fotos y autorizaciones vigentes.
BEGIN;
DROP FUNCTION public.swl_v59_set_my_unified_photo(text,text,text,text);
DROP TRIGGER swl_v59_unified_photo_invalidate ON swl_private.player_identity;
DROP FUNCTION swl_private.v59_unified_photo_invalidate();
GRANT EXECUTE ON FUNCTION public.swl_v59_set_my_sports_photo(text,text) TO authenticated;
COMMIT;
