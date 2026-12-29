-- Candidata de reversión: bloquea nuevas lecturas deportivas por esta propuesta.
-- Conserva los archivos y el registro de autorizaciones para un procedimiento de retención aprobado.
BEGIN;
DROP POLICY swl_v59_sports_photo_insert ON storage.objects;
DROP POLICY swl_v59_sports_photo_select ON storage.objects;
DROP POLICY swl_v59_sports_photo_delete ON storage.objects;
DROP FUNCTION public.swl_v59_sports_photo_paths(uuid[]);
DROP FUNCTION public.swl_v59_set_my_sports_photo(text,text);
DROP FUNCTION public.swl_v59_my_sports_photo();
DROP FUNCTION swl_private.v59_sports_photo_readable(text);
DROP FUNCTION swl_private.v59_sports_photo_own(text);
ALTER TABLE swl_private.v59_sports_photo RENAME TO v59_sports_photo_archived;
REVOKE ALL ON swl_private.v59_sports_photo_archived FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
