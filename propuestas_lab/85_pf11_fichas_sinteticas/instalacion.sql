BEGIN;
SET LOCAL lock_timeout='5s';
DO $check$ BEGIN
  IF strpos(pg_get_functiondef('public.swl_push_dispatch_tick()'::regprocedure),
      'https://wgeziptdoabyicufnrfk.supabase.co/functions/v1/swl-fcm-dispatch')=0
     OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.v59_fan_can_list(uuid)'::regprocedure) IS DISTINCT FROM 'a0624cc26f377e84219296d2296cbedd' OR
     (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_v59_fan_players(text,uuid,uuid,integer,integer)'::regprocedure) IS DISTINCT FROM 'a61a830498915bb1e997608a278982ff'
  THEN RAISE EXCEPTION 'PF85_PROYECTO_O_CONTRATO'; END IF;
END $check$;
CREATE TEMP TABLE pf85_acl ON COMMIT DROP AS
SELECT oid,to_jsonb(p)-'prosrc' AS metadata FROM pg_proc p WHERE oid IN ('swl_private.v59_fan_can_list(uuid)'::regprocedure, 'public.swl_v59_fan_players(text,uuid,uuid,integer,integer)'::regprocedure);
LOCK TABLE public.players IN SHARE MODE;
CREATE TABLE swl_private.pf_lab_synthetic_player (
  player_id uuid PRIMARY KEY REFERENCES public.players(id) ON DELETE CASCADE,
  swl_code text NOT NULL UNIQUE,
  classification text NOT NULL DEFAULT 'synthetic_test_data'
    CHECK(classification='synthetic_test_data')
);
ALTER TABLE swl_private.pf_lab_synthetic_player ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE swl_private.pf_lab_synthetic_player FROM PUBLIC, anon, authenticated, service_role;
INSERT INTO swl_private.pf_lab_synthetic_player(player_id,swl_code) VALUES
  ('0646d4a4-817d-48e3-9347-5881da1310b8','SWL-0004'),
  ('0b83d7ad-6bfa-4e2d-bab3-02540dcf557f','SWL-0001'),
  ('12997c9f-f052-4e2e-ac84-7af9e6eca146','SWL-0026'),
  ('1960bd0e-ff87-4202-928f-813ae8af3e4a','SWL-0029'),
  ('1ab845cd-6fc3-4836-906a-5c7f3937d455','SWL-0027'),
  ('1f35a893-6011-4392-9e09-eafb2e60db7a','SWL-0008'),
  ('20dfc635-64af-4c80-b41b-21d31917bbc2','SWL-0012'),
  ('257d0051-23b4-4f7f-898e-1ae41f0a958a','SWL-0020'),
  ('29a6664d-a77b-48f5-b34d-32b3e52078c6','SWL-0018'),
  ('2d3ca341-0451-4470-aca4-2d97a0f89335','SWL-0021'),
  ('2e17ef52-0343-4851-99c4-91eb3955a0ad','SWL-0030'),
  ('3110d201-f0c3-4f16-bcc5-443e1dd493cd','SWL-0016'),
  ('366118b0-2fbd-41b9-b314-e1d4aafcb026','SWL-0013'),
  ('3cc96468-8db2-43ec-835a-65a4142e7e48','SWL-0015'),
  ('3ef19af8-5121-4c98-8764-8d67999ca8d1','SWL-0023'),
  ('424ff54d-fcbe-4140-9a6c-98d7feacbca3','SWL-0014'),
  ('48d86069-e063-4b9c-ae6d-134ce65f315a','SWL-0011'),
  ('5eb2f4b2-098f-434f-953c-b3cc355ea6b7','SWL-0002'),
  ('64159dec-0b68-496a-bf62-b0f0161b7aa8','SWL-0028'),
  ('6466e3d9-d568-4c93-acae-0da08b80d850','SWL-0003'),
  ('6a3172f0-51e6-4d49-aece-0937b39558cc','SWL-0033'),
  ('9211201c-9791-4682-8a13-7b6733b1977a','SWL-0032'),
  ('9f607fe9-de9e-4b6a-adb6-dc09e5f7038e','SWL-0025'),
  ('af7295cb-5eaf-4eae-9179-04eea209fcfa','SWL-0005'),
  ('b9a8a3eb-f842-4ff2-abee-f2136796fc97','SWL-0007'),
  ('c20f4e3d-6f34-40ba-85e9-c5c98ab9eb0f','SWL-0034'),
  ('d49f4848-a5ec-4985-aa2c-f375783de6a3','SWL-0022'),
  ('d87c0782-9fae-49f5-93f1-abad1492ab7d','SWL-0031'),
  ('ece0ac8f-c0ce-4b84-b73f-c83840ede16e','SWL-0010'),
  ('ee4576f2-aaf1-4cf9-bd6f-44461a3838ec','SWL-0009'),
  ('f47eaac2-5c7c-46eb-8d4a-5c14d759c4f8','SWL-0019'),
  ('f48f944a-0698-45a2-bedf-6626d71d803a','SWL-0024'),
  ('fb069f7f-8a84-46eb-9032-ae0c8c3c563e','SWL-0017'),
  ('fe32a09c-944d-44d5-9f78-87ce40e545b1','SWL-0006');
DO $scope$ BEGIN
  IF (SELECT count(*) FROM public.players) <> 34
     OR (SELECT count(*) FROM swl_private.pf_lab_synthetic_player s JOIN public.players p
       ON p.id=s.player_id AND p.universal_id=s.swl_code) <> 34
  THEN RAISE EXCEPTION 'PF85_PADRON_DISTINTO'; END IF;
END $scope$;
CREATE OR REPLACE FUNCTION swl_private.v59_fan_can_list(p_player uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  SELECT (EXISTS (SELECT FROM swl_private.v59_fan_adult_authorization a
    WHERE a.player_id=p_player AND a.revoked_at IS NULL)
    OR (EXISTS (SELECT FROM swl_private.pf_lab_synthetic_player s
      JOIN public.players p ON p.id=s.player_id AND p.universal_id=s.swl_code
      WHERE s.player_id=p_player)
      AND NOT EXISTS (SELECT FROM swl_private.v59_fan_adult_authorization a
        WHERE a.player_id=p_player AND a.revoked_at IS NOT NULL)))
    AND NOT EXISTS (SELECT FROM swl_private.v59_public_player v
      WHERE v.player_id=p_player AND NOT v.listed)
$function$;
CREATE OR REPLACE FUNCTION public.swl_v59_fan_players(p_term text DEFAULT NULL::text, p_player_id uuid DEFAULT NULL::uuid, p_team_id uuid DEFAULT NULL::uuid, p_limit integer DEFAULT 25, p_offset integer DEFAULT 0)
 RETURNS TABLE(id uuid, name text, code text, number text, primary_position text, secondary_position text, photo_url text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  WITH query AS (SELECT lower(translate(btrim(coalesce(p_term,'')),'áéíóúüñÁÉÍÓÚÜÑ','aeiouunAEIOUUN')) term)
  SELECT p.id,concat_ws(' ',p.first_name,p.last_name),p.universal_id::text,
    p.jersey_number::text,p.primary_position::text,p.secondary_position::text,a.approved_photo_url
  FROM public.players p
  LEFT JOIN swl_private.v59_fan_adult_authorization a ON a.player_id=p.id
  CROSS JOIN query q
  WHERE auth.uid() IS NOT NULL AND swl_private.v59_fan_can_list(p.id)
    AND (p_player_id IS NULL OR p.id=p_player_id)
    AND (p_team_id IS NULL OR EXISTS (SELECT FROM public.rosters r WHERE r.player_id=p.id
      AND r.team_id=p_team_id AND r.removed_at IS NULL))
    AND (p_player_id IS NOT NULL OR p_team_id IS NOT NULL OR length(q.term) BETWEEN 2 AND 100)
    AND (q.term='' OR (length(q.term) BETWEEN 2 AND 100 AND (
      (q.term ~ '^(swl-)?[0-9]+$'
        AND lower(p.universal_id::text)=CASE WHEN left(q.term,4)='swl-' THEN q.term ELSE 'swl-'||q.term END)
      OR strpos(lower(translate(concat_ws(' ',p.first_name,p.last_name),'áéíóúüñÁÉÍÓÚÜÑ','aeiouunAEIOUUN')),q.term)>0
      OR EXISTS (SELECT FROM public.rosters r JOIN public.teams t ON t.id=r.team_id
        WHERE r.player_id=p.id AND r.removed_at IS NULL
          AND (p_team_id IS NULL OR t.id=p_team_id)
          AND ((strpos(lower(translate(t.name,'áéíóúüñÁÉÍÓÚÜÑ','aeiouunAEIOUUN')),q.term)>0 OR
            (q.term ~ '^(swl-)?[0-9]+$' AND lower(to_jsonb(t)->>'team_code')=
              CASE WHEN left(q.term,4)='swl-' THEN q.term ELSE 'swl-'||q.term END)))))))
  ORDER BY lower(translate(concat_ws(' ',p.first_name,p.last_name),'áéíóúüñÁÉÍÓÚÜÑ','aeiouunAEIOUUN')),p.id
  LIMIT greatest(1,least(coalesce(p_limit,25),50)) OFFSET greatest(coalesce(p_offset,0),0)
$function$;
DO $verify$ BEGIN
  IF EXISTS(SELECT FROM pg_temp.pf85_acl b JOIN pg_proc p ON p.oid=b.oid
            WHERE b.metadata IS DISTINCT FROM to_jsonb(p)-'prosrc')
  THEN RAISE EXCEPTION 'PF85_ACL'; END IF;
END $verify$;
DO $check$ BEGIN
  IF strpos(pg_get_functiondef('public.swl_push_dispatch_tick()'::regprocedure),
      'https://wgeziptdoabyicufnrfk.supabase.co/functions/v1/swl-fcm-dispatch')=0
     OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.v59_fan_can_list(uuid)'::regprocedure) IS DISTINCT FROM '73a4f2a0782efbbb91b25098de7132ba' OR
     (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_v59_fan_players(text,uuid,uuid,integer,integer)'::regprocedure) IS DISTINCT FROM 'f45882cfcd7bb75572e3118141c3fcd8'
  THEN RAISE EXCEPTION 'PF85_PROYECTO_O_CONTRATO'; END IF;
END $check$;
COMMIT;
