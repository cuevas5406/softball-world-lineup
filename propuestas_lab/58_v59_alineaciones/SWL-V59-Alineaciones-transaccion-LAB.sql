BEGIN;

DO $$
BEGIN
  IF to_regprocedure('public.swl_can_manage_roster(uuid)') IS NULL THEN
    RAISE EXCEPTION 'MISSING_ROSTER_AUTHORITY';
  END IF;
  PERFORM team_id,player_id,removed_at FROM public.rosters LIMIT 0;
  PERFORM game_id,team_id,lineup,pitcher_id,pitcher_bats,designated_hitter_id,
    defensive_positions,updated_at FROM public.swl_game_lineups LIMIT 0;
  PERFORM id,first_name,last_name FROM public.players LIMIT 0;
END
$$;

CREATE TABLE swl_private.v59_lineup_templates (
  team_id uuid PRIMARY KEY REFERENCES public.teams(id) ON DELETE CASCADE,
  revision integer NOT NULL DEFAULT 0,
  templates jsonb NOT NULL DEFAULT '{}'::jsonb,
  default_id uuid,
  CHECK (default_id IS NULL OR templates ? default_id::text)
);
ALTER TABLE swl_private.v59_lineup_templates ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.v59_lineup_templates FROM PUBLIC, anon, authenticated;

CREATE FUNCTION swl_private.v59_lineup_template_snapshot(p_team uuid,p_draft jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path='' AS $$
DECLARE
  selected text[];
  defense text[];
  positions jsonb;
  pitcher text;
  dh text;
  bats boolean;
  labels jsonb;
BEGIN
  IF jsonb_typeof(p_draft) IS DISTINCT FROM 'object' OR
     jsonb_typeof(p_draft->'selected') IS DISTINCT FROM 'array' OR
     jsonb_typeof(p_draft->'positions') IS DISTINCT FROM 'object' OR
     jsonb_typeof(p_draft->'pitcherBats') IS DISTINCT FROM 'boolean' THEN
    RAISE EXCEPTION 'INVALID_TEMPLATE';
  END IF;
  positions := p_draft->'positions';
  bats := (p_draft->>'pitcherBats')::boolean;
  dh := p_draft->>'designatedId';
  SELECT array_agg(value ORDER BY ord) INTO selected
    FROM jsonb_array_elements_text(p_draft->'selected') WITH ORDINALITY a(value,ord);
  SELECT array_agg(key),max(key) FILTER (WHERE value='P') INTO defense,pitcher
    FROM jsonb_each_text(positions);
  IF coalesce(cardinality(selected),0) NOT BETWEEN 9 AND 13 OR
     cardinality(selected) <> (SELECT count(DISTINCT x) FROM unnest(selected) x) OR
     coalesce(cardinality(defense),0) NOT BETWEEN 9 AND 10 OR
     NOT ARRAY['P','C','1B','2B','3B','SS','LF','CF','RF'] <@
       ARRAY(SELECT value FROM jsonb_each_text(positions)) OR
     cardinality(defense) <> (SELECT count(DISTINCT value) FROM jsonb_each_text(positions)) OR
     EXISTS (SELECT FROM jsonb_each_text(positions) WHERE value IS NULL OR
       value NOT IN ('P','C','1B','2B','3B','SS','LF','CF','RF','SF')) OR
     EXISTS (SELECT FROM unnest(defense) x WHERE x<>pitcher AND NOT x=ANY(selected)) OR
     (pitcher=ANY(selected)) IS DISTINCT FROM bats OR
     (bats AND dh IS NOT NULL) OR
     (NOT bats AND (dh IS NULL OR NOT dh=ANY(selected) OR positions ? dh)) THEN
    RAISE EXCEPTION 'INVALID_TEMPLATE';
  END IF;
  IF EXISTS (SELECT FROM unnest(selected || defense) x
      WHERE NOT EXISTS (SELECT FROM public.rosters r
        WHERE r.team_id=p_team AND r.player_id::text=x AND r.removed_at IS NULL)) THEN
    RAISE EXCEPTION 'TEMPLATE_ROSTER_CHANGED';
  END IF;
  SELECT coalesce(jsonb_object_agg(p.id::text,concat_ws(' ',p.first_name,p.last_name)), '{}'::jsonb)
    INTO labels FROM public.players p WHERE p.id::text=ANY(selected || defense);
  RETURN jsonb_build_object('selected',to_jsonb(selected),'positions',positions,
    'pitcherBats',bats,'designatedId',dh,'labels',labels);
END $$;
REVOKE ALL ON FUNCTION swl_private.v59_lineup_template_snapshot(uuid,jsonb) FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.swl_v59_lineup_templates(
  p_team uuid,p_game uuid,p_operation text DEFAULT 'read',
  p_revision integer DEFAULT NULL,p_id uuid DEFAULT NULL,
  p_name text DEFAULT NULL,p_draft jsonb DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE
  current_row swl_private.v59_lineup_templates%ROWTYPE;
  name text := btrim(p_name);
  template jsonb;
  last_used jsonb;
  template_id uuid := p_id;
BEGIN
  IF auth.uid() IS NULL OR public.swl_can_manage_roster(p_team) IS NOT TRUE THEN
    RAISE EXCEPTION 'TEMPLATE_ACCESS_DENIED' USING ERRCODE='42501';
  END IF;
  IF p_operation='read' THEN
    SELECT * INTO current_row FROM swl_private.v59_lineup_templates WHERE team_id=p_team;
  ELSE
    IF p_operation IS NULL OR p_operation NOT IN ('create','update','duplicate','delete','default') OR p_revision IS NULL THEN
      RAISE EXCEPTION 'INVALID_TEMPLATE_OPERATION';
    END IF;
    INSERT INTO swl_private.v59_lineup_templates(team_id) VALUES(p_team)
      ON CONFLICT(team_id) DO NOTHING;
    SELECT * INTO current_row FROM swl_private.v59_lineup_templates WHERE team_id=p_team FOR UPDATE;
    IF current_row.revision<>p_revision THEN
      RAISE EXCEPTION 'STALE_TEMPLATE_REVISION' USING ERRCODE='40001';
    END IF;
    IF p_operation<>'create' AND NOT (current_row.templates ? coalesce(template_id::text,'')) THEN
      RAISE EXCEPTION 'TEMPLATE_NOT_FOUND';
    END IF;
    IF p_operation IN ('create','duplicate','update') THEN
      IF name IS NULL OR char_length(name) NOT BETWEEN 1 AND 60 THEN
        RAISE EXCEPTION 'INVALID_TEMPLATE_NAME';
      END IF;
      IF p_operation IN ('create','duplicate') AND
         (SELECT count(*) FROM jsonb_object_keys(current_row.templates))>=50 THEN
        RAISE EXCEPTION 'TEMPLATE_LIMIT';
      END IF;
      IF p_operation='duplicate' OR (p_operation='update' AND p_draft IS NULL) THEN
        template := current_row.templates->template_id::text->'draft';
      ELSE
        template := swl_private.v59_lineup_template_snapshot(p_team,p_draft);
      END IF;
      IF p_operation IN ('create','duplicate') THEN template_id := gen_random_uuid(); END IF;
      current_row.templates := jsonb_set(current_row.templates,ARRAY[template_id::text],
        jsonb_build_object('name',name,'draft',template));
    ELSIF p_operation='delete' THEN
      IF current_row.default_id=template_id THEN current_row.default_id := NULL; END IF;
      current_row.templates := current_row.templates-template_id::text;
    ELSE
      current_row.default_id := template_id;
    END IF;
    UPDATE swl_private.v59_lineup_templates
      SET templates=current_row.templates,default_id=current_row.default_id,revision=revision+1
      WHERE team_id=p_team RETURNING * INTO current_row;
  END IF;

  SELECT jsonb_build_object('lineup',l.lineup,'positions',l.defensive_positions,
    'pitcherBats',l.pitcher_bats,'designatedId',l.designated_hitter_id,
    'pitcherId',l.pitcher_id,
    'labels',(SELECT coalesce(jsonb_object_agg(p.id::text,concat_ws(' ',p.first_name,p.last_name)),'{}'::jsonb)
      FROM public.players p WHERE l.defensive_positions ? p.id::text OR p.id=l.pitcher_id OR
        EXISTS (SELECT FROM jsonb_array_elements(l.lineup) slot WHERE slot->>'player_id'=p.id::text)))
    INTO last_used FROM public.swl_game_lineups l
    JOIN public.swl_live_games g ON g.id=l.game_id
    WHERE l.team_id=p_team AND l.game_id IS DISTINCT FROM p_game
      AND g.status IN ('IN_PROGRESS','FINAL','OFFICIAL')
    ORDER BY l.updated_at DESC NULLS LAST,l.game_id DESC LIMIT 1;

  RETURN jsonb_build_object('revision',coalesce(current_row.revision,0),
    'templates',coalesce(current_row.templates,'{}'::jsonb),
    'defaultId',current_row.default_id,'lastUsed',last_used);
END $$;

REVOKE ALL ON FUNCTION public.swl_v59_lineup_templates(uuid,uuid,text,integer,uuid,text,jsonb)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.swl_v59_lineup_templates(uuid,uuid,text,integer,uuid,text,jsonb)
  TO authenticated;

DO $$
BEGIN
  IF has_table_privilege('authenticated','swl_private.v59_lineup_templates','SELECT')
     OR has_function_privilege('anon','public.swl_v59_lineup_templates(uuid,uuid,text,integer,uuid,text,jsonb)','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.swl_v59_lineup_templates(uuid,uuid,text,integer,uuid,text,jsonb)','EXECUTE')
     OR NOT (SELECT relrowsecurity FROM pg_class WHERE oid='swl_private.v59_lineup_templates'::regclass) THEN
    RAISE EXCEPTION 'INVALID_TEMPLATE_PERMISSIONS';
  END IF;
END
$$;

COMMIT;
