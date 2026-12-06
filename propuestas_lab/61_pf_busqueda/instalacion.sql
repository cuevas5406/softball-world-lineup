BEGIN;
SET LOCAL lock_timeout='5s';
CREATE OR REPLACE FUNCTION public.swl_v59_fan_players(
  p_term text DEFAULT NULL, p_player_id uuid DEFAULT NULL, p_team_id uuid DEFAULT NULL,
  p_limit integer DEFAULT 25, p_offset integer DEFAULT 0
)
RETURNS TABLE (id uuid, name text, code text, number text, primary_position text,
  secondary_position text, photo_url text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $directory$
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
$directory$;

CREATE OR REPLACE FUNCTION public.swl_v59_fan_team_search(p_term text)
RETURNS TABLE(id uuid,name text,province text,team_code text,logo_path text,logo_url text,primary_color text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $team$
  WITH q AS (SELECT lower(translate(btrim(coalesce(p_term,'')),'áéíóúüñÁÉÍÓÚÜÑ','aeiouunAEIOUUN')) AS term)
  SELECT t.id,t.name::text,to_jsonb(t)->>'province',to_jsonb(t)->>'team_code',
    to_jsonb(t)->>'logo_path',to_jsonb(t)->>'logo_url',to_jsonb(t)->>'primary_color'
  FROM public.teams t CROSS JOIN q
  WHERE auth.uid() IS NOT NULL AND length(q.term) BETWEEN 2 AND 100
    AND (strpos(lower(translate(t.name,'áéíóúüñÁÉÍÓÚÜÑ','aeiouunAEIOUUN')),q.term)>0
      OR (q.term ~ '^(swl-)?[0-9]+$' AND lower(to_jsonb(t)->>'team_code')=
        CASE WHEN left(q.term,4)='swl-' THEN q.term ELSE 'swl-'||q.term END))
  ORDER BY lower(translate(t.name,'áéíóúüñÁÉÍÓÚÜÑ','aeiouunAEIOUUN')),t.id LIMIT 25
$team$;

DO $check$
DECLARE fn regprocedure;
BEGIN
  FOREACH fn IN ARRAY ARRAY['public.swl_v59_fan_team_search(text)'::regprocedure,
    'public.swl_v59_fan_players(text,uuid,uuid,integer,integer)'::regprocedure]
  LOOP
    IF has_function_privilege('anon',fn,'EXECUTE')
      OR NOT has_function_privilege('authenticated',fn,'EXECUTE') THEN
      RAISE EXCEPTION 'PF_16_PERMISOS';
    END IF;
  END LOOP;
END
$check$;
COMMIT;
