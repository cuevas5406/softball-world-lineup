-- CANDIDATA: no ejecutar en LAB o producción sin autorización y ensayo aislado.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='60s';
DO $pre$
BEGIN
 IF to_regprocedure('swl_private.v59_fan_can_list(uuid)') IS NULL OR
    to_regclass('swl_private.player_identity') IS NULL OR
    NOT EXISTS (SELECT 1 FROM storage.buckets WHERE id='swl-player-photos' AND NOT public) OR
    NOT EXISTS (SELECT 1 FROM pg_class WHERE oid='storage.objects'::regclass AND relrowsecurity)
 THEN RAISE EXCEPTION 'SWL_SPORTS_PHOTO_DEPENDENCIES'; END IF;
END $pre$;

-- Copia deportiva separada de la foto privada: sports/<player uuid>/<nonce>.jpg.
-- No credenciales, datos personales ni URL firmadas almacenadas.
CREATE TABLE swl_private.v59_sports_photo (
 player_id uuid PRIMARY KEY REFERENCES public.players(id) ON DELETE CASCADE,
 object_path text NOT NULL UNIQUE,
 authorized_at timestamptz NOT NULL DEFAULT now(),
 CHECK (object_path ~ '^sports/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}[.]jpg$'),
 CHECK (split_part(object_path,'/',2)=player_id::text)
);
ALTER TABLE swl_private.v59_sports_photo ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.v59_sports_photo FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION swl_private.v59_sports_photo_own(p_path text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 SELECT auth.uid() IS NOT NULL AND p_path ~ '^sports/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}[.]jpg$'
 AND EXISTS (SELECT 1 FROM swl_private.player_identity i
  WHERE i.account_id=auth.uid() AND i.player_id::text=split_part(p_path,'/',2))
$$;
REVOKE ALL ON FUNCTION swl_private.v59_sports_photo_own(text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION swl_private.v59_sports_photo_own(text) TO authenticated;

CREATE FUNCTION swl_private.v59_sports_photo_readable(p_path text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 SELECT auth.uid() IS NOT NULL AND EXISTS (
  SELECT 1 FROM swl_private.v59_sports_photo s
  WHERE s.object_path=p_path AND swl_private.v59_fan_can_list(s.player_id))
$$;
REVOKE ALL ON FUNCTION swl_private.v59_sports_photo_readable(text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION swl_private.v59_sports_photo_readable(text) TO authenticated;

-- No se reutiliza la ruta de una foto autorizada: reemplazar/revocar primero.
CREATE FUNCTION swl_private.v59_sports_photo_own_unregistered(p_path text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 SELECT swl_private.v59_sports_photo_own(p_path) AND NOT EXISTS (
  SELECT 1 FROM swl_private.v59_sports_photo s WHERE s.object_path=p_path)
$$;
REVOKE ALL ON FUNCTION swl_private.v59_sports_photo_own_unregistered(text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION swl_private.v59_sports_photo_own_unregistered(text) TO authenticated;

-- Extiende solo el subdirectorio deportivo. No cambia acceso a los objetos privados preexistentes.
CREATE POLICY swl_v59_sports_photo_insert ON storage.objects FOR INSERT TO authenticated
 WITH CHECK (bucket_id='swl-player-photos' AND swl_private.v59_sports_photo_own_unregistered(name));
CREATE POLICY swl_v59_sports_photo_select ON storage.objects FOR SELECT TO authenticated
 USING (bucket_id='swl-player-photos' AND (swl_private.v59_sports_photo_own(name) OR swl_private.v59_sports_photo_readable(name)));
CREATE POLICY swl_v59_sports_photo_delete ON storage.objects FOR DELETE TO authenticated
 USING (bucket_id='swl-player-photos' AND swl_private.v59_sports_photo_own_unregistered(name));

-- Las políticas permisivas se combinan con OR; estas guardas restrictivas impiden
-- que una autorización antigua permita acceder a la nueva ruta reservada.
CREATE POLICY swl_v59_sports_photo_guard_select ON storage.objects AS RESTRICTIVE FOR SELECT TO authenticated
 USING (CASE WHEN bucket_id='swl-player-photos' AND name LIKE 'sports/%'
  THEN swl_private.v59_sports_photo_own(name) OR swl_private.v59_sports_photo_readable(name) ELSE true END);
CREATE POLICY swl_v59_sports_photo_guard_insert ON storage.objects AS RESTRICTIVE FOR INSERT TO authenticated
 WITH CHECK (CASE WHEN bucket_id='swl-player-photos' AND name LIKE 'sports/%'
  THEN swl_private.v59_sports_photo_own_unregistered(name) ELSE true END);
CREATE POLICY swl_v59_sports_photo_guard_delete ON storage.objects AS RESTRICTIVE FOR DELETE TO authenticated
 USING (CASE WHEN bucket_id='swl-player-photos' AND name LIKE 'sports/%'
  THEN swl_private.v59_sports_photo_own_unregistered(name) ELSE true END);
CREATE POLICY swl_v59_sports_photo_guard_update ON storage.objects AS RESTRICTIVE FOR UPDATE TO authenticated
 USING (NOT (bucket_id='swl-player-photos' AND name LIKE 'sports/%'))
 WITH CHECK (NOT (bucket_id='swl-player-photos' AND name LIKE 'sports/%'));
CREATE POLICY swl_v59_sports_photo_guard_anon ON storage.objects AS RESTRICTIVE FOR ALL TO anon
 USING (NOT (bucket_id='swl-player-photos' AND name LIKE 'sports/%'))
 WITH CHECK (NOT (bucket_id='swl-player-photos' AND name LIKE 'sports/%'));

CREATE FUNCTION public.swl_v59_my_sports_photo()
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 SELECT jsonb_build_object('player_id',i.player_id,'eligible',swl_private.v59_fan_can_list(i.player_id),
   'object_path',s.object_path)
 FROM swl_private.player_identity i LEFT JOIN swl_private.v59_sports_photo s ON s.player_id=i.player_id
 WHERE i.account_id=auth.uid() AND auth.uid() IS NOT NULL
$$;
REVOKE ALL ON FUNCTION public.swl_v59_my_sports_photo() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_my_sports_photo() TO authenticated;

CREATE FUNCTION public.swl_v59_set_my_sports_photo(p_expected text,p_path text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_player uuid; v_current text;
BEGIN
 SELECT i.player_id INTO v_player FROM swl_private.player_identity i WHERE i.account_id=auth.uid() FOR UPDATE;
 IF v_player IS NULL THEN RAISE EXCEPTION 'SWL_SPORTS_PHOTO_ACCESS' USING ERRCODE='42501'; END IF;
 SELECT s.object_path INTO v_current FROM swl_private.v59_sports_photo s WHERE s.player_id=v_player;
 IF v_current IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'SWL_SPORTS_PHOTO_CONFLICT' USING ERRCODE='40001'; END IF;
 IF p_path IS NULL THEN
   DELETE FROM swl_private.v59_sports_photo WHERE player_id=v_player;
   RETURN jsonb_build_object('player_id',v_player,'object_path',NULL);
 END IF;
 IF swl_private.v59_fan_can_list(v_player) IS DISTINCT FROM true OR swl_private.v59_sports_photo_own(p_path) IS DISTINCT FROM true
 OR NOT EXISTS (SELECT 1 FROM storage.objects o WHERE o.bucket_id='swl-player-photos' AND o.name=p_path
   AND lower(coalesce(o.metadata->>'mimetype',''))='image/jpeg'
   AND CASE WHEN o.metadata->>'size' ~ '^[0-9]{1,8}$' THEN (o.metadata->>'size')::int BETWEEN 3 AND 2097152 ELSE false END)
 THEN RAISE EXCEPTION 'SWL_SPORTS_PHOTO_NOT_AUTHORIZED' USING ERRCODE='42501'; END IF;
 INSERT INTO swl_private.v59_sports_photo(player_id,object_path) VALUES(v_player,p_path)
 ON CONFLICT(player_id) DO UPDATE SET object_path=EXCLUDED.object_path,authorized_at=now();
 RETURN jsonb_build_object('player_id',v_player,'object_path',p_path);
END $$;
REVOKE ALL ON FUNCTION public.swl_v59_set_my_sports_photo(text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_set_my_sports_photo(text,text) TO authenticated;

CREATE FUNCTION public.swl_v59_sports_photo_paths(p_player_ids uuid[])
RETURNS TABLE(player_id uuid,object_path text) LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 SELECT s.player_id,s.object_path FROM swl_private.v59_sports_photo s
 JOIN storage.objects o ON o.bucket_id='swl-player-photos' AND o.name=s.object_path
 WHERE auth.uid() IS NOT NULL AND cardinality(p_player_ids) BETWEEN 1 AND 100
 AND s.player_id=ANY(p_player_ids) AND swl_private.v59_fan_can_list(s.player_id)
$$;
REVOKE ALL ON FUNCTION public.swl_v59_sports_photo_paths(uuid[]) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_sports_photo_paths(uuid[]) TO authenticated;
COMMIT;
