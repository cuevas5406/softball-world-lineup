BEGIN;
SET LOCAL lock_timeout='5s';
DO $check$ BEGIN
  IF strpos(pg_get_functiondef('public.swl_push_dispatch_tick()'::regprocedure),
      'https://wgeziptdoabyicufnrfk.supabase.co/functions/v1/swl-fcm-dispatch')=0
     OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.v59_fan_can_list(uuid)'::regprocedure) IS DISTINCT FROM '73a4f2a0782efbbb91b25098de7132ba' OR
     (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_v59_fan_players(text,uuid,uuid,integer,integer)'::regprocedure) IS DISTINCT FROM 'f45882cfcd7bb75572e3118141c3fcd8'
  THEN RAISE EXCEPTION 'PF85_PROYECTO_O_CONTRATO'; END IF;
END $check$;
CREATE TEMP TABLE pf85_acl ON COMMIT DROP AS
SELECT oid,to_jsonb(p)-'prosrc' AS metadata FROM pg_proc p WHERE oid IN ('swl_private.v59_fan_can_list(uuid)'::regprocedure, 'public.swl_v59_fan_players(text,uuid,uuid,integer,integer)'::regprocedure);
CREATE OR REPLACE FUNCTION swl_private.v59_fan_can_list(p_player uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  SELECT EXISTS (SELECT FROM swl_private.v59_fan_adult_authorization a
    WHERE a.player_id=p_player AND a.revoked_at IS NULL)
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
  JOIN swl_private.v59_fan_adult_authorization a ON a.player_id=p.id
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
DROP TABLE swl_private.pf_lab_synthetic_player;
DO $verify$ BEGIN
  IF EXISTS(SELECT FROM pg_temp.pf85_acl b JOIN pg_proc p ON p.oid=b.oid
            WHERE b.metadata IS DISTINCT FROM to_jsonb(p)-'prosrc')
  THEN RAISE EXCEPTION 'PF85_ACL'; END IF;
END $verify$;
DO $check$ BEGIN
  IF strpos(pg_get_functiondef('public.swl_push_dispatch_tick()'::regprocedure),
      'https://wgeziptdoabyicufnrfk.supabase.co/functions/v1/swl-fcm-dispatch')=0
     OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.v59_fan_can_list(uuid)'::regprocedure) IS DISTINCT FROM 'a0624cc26f377e84219296d2296cbedd' OR
     (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_v59_fan_players(text,uuid,uuid,integer,integer)'::regprocedure) IS DISTINCT FROM 'a61a830498915bb1e997608a278982ff'
  THEN RAISE EXCEPTION 'PF85_PROYECTO_O_CONTRATO'; END IF;
END $check$;
COMMIT;
