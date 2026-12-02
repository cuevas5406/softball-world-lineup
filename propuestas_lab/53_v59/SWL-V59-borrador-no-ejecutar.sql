-- Borrador V5.9. Requiere ensayos aislados y revisión del esquema efectivo.
-- No autorizado para ejecución ni instalación en LAB.
BEGIN;

CREATE FUNCTION public.swl_v59_record_fielding_play(
  p_game_id uuid, p_expected_version bigint, p_action text, p_batter_id uuid,
  p_data jsonb, p_credits jsonb
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  g public.swl_live_games%ROWTYPE;
  defense public.swl_game_lineups%ROWTYPE;
  event public.swl_game_events%ROWTYPE;
  credit jsonb;
  player_id uuid;
  position text;
  seen uuid[] := ARRAY[]::uuid[];
  putouts integer := 0;
  errors integer := 0;
  actual_outs integer;
  event_type text := p_action;
  actor uuid := auth.uid();
BEGIN
  IF actor IS NULL THEN
    RAISE EXCEPTION 'SWL_V59_AUTH_REQUIRED' USING ERRCODE = '42501';
  END IF;
  IF p_action IS NULL OR p_action NOT IN (
    'OUT', 'DOUBLE_PLAY', 'ERROR', 'HIT_WITH_OUT', 'RUNNER_OUT', 'SACRIFICE_FLY'
  ) OR jsonb_typeof(p_data) IS DISTINCT FROM 'object' OR
     jsonb_typeof(p_credits) IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'SWL_V59_FIELDING_INVALID' USING ERRCODE = '22023';
  END IF;
  IF jsonb_array_length(p_credits) NOT BETWEEN 1 AND 9 THEN
    RAISE EXCEPTION 'SWL_V59_FIELDING_COUNT' USING ERRCODE = '22023';
  END IF;

  -- Reuses the engine's authenticated manager, live status and version checks.
  g := public.swl_v56_lock_batting_turn(p_game_id, p_expected_version);
  SELECT l.* INTO STRICT defense FROM public.swl_game_lineups l
    WHERE l.game_id = g.id
      AND l.team_id = CASE WHEN g.is_top THEN g.home_team_id ELSE g.away_team_id END
    FOR SHARE;

  FOR credit IN SELECT value FROM jsonb_array_elements(p_credits) LOOP
    IF jsonb_typeof(credit) IS DISTINCT FROM 'object'
      OR NOT (credit ?& ARRAY['player_id','position','putouts','assist','errors'])
      OR (credit - ARRAY['player_id','position','putouts','assist','errors']) <> '{}'::jsonb
      OR coalesce(credit->>'player_id','') !~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
      OR coalesce(credit->>'putouts','') !~ '^[0-3]$'
      OR jsonb_typeof(credit->'putouts') IS DISTINCT FROM 'number'
      OR jsonb_typeof(credit->'assist') IS DISTINCT FROM 'boolean'
      OR credit->'errors' NOT IN ('0'::jsonb,'1'::jsonb) THEN
      RAISE EXCEPTION 'SWL_V59_FIELDING_INVALID' USING ERRCODE = '22023';
    END IF;
    player_id := (credit->>'player_id')::uuid;
    position := credit->>'position';
    IF player_id = ANY(seen)
       OR position IS NULL OR position NOT IN ('P','C','1B','2B','3B','SS','LF','CF','RF')
       OR (CASE WHEN position = 'P' THEN defense.pitcher_id IS DISTINCT FROM player_id
               ELSE (defense.defensive_positions->>player_id::text) IS DISTINCT FROM position
           END) THEN
      RAISE EXCEPTION 'SWL_V59_FIELDER_NOT_ACTIVE' USING ERRCODE = '22023';
    END IF;
    seen := array_append(seen, player_id);
    putouts := putouts + (credit->>'putouts')::integer;
    errors := errors + (credit->>'errors')::integer;
    IF (credit->>'assist')::boolean AND p_action = 'ERROR'
       AND coalesce(credit->>'putouts','0') = '0'
       AND (credit->>'errors')::integer > 0 THEN
      RAISE EXCEPTION 'SWL_V59_FIELDING_CONFLICT' USING ERRCODE = '22023';
    END IF;
  END LOOP;

  IF putouts > 3 OR (p_action = 'DOUBLE_PLAY' AND putouts > 2)
      OR errors > 1 OR (errors > 0 AND p_action <> 'ERROR') THEN
    RAISE EXCEPTION 'SWL_V59_FIELDING_TOTAL' USING ERRCODE = '22023';
  END IF;

  CASE p_action
    WHEN 'OUT' THEN
      PERFORM public.swl_v56_record_plate_action(g.id,g.version,p_action,p_batter_id);
    WHEN 'DOUBLE_PLAY' THEN
      IF p_data ? 'advances' THEN
        PERFORM public.swl_v57_double_play_advanced(
          g.id,g.version,(p_data->>'source')::integer,p_data->'advances',p_data->>'third_out');
      ELSE
        PERFORM public.swl_v57_double_play(g.id,g.version,(p_data->>'source')::integer);
      END IF;
    WHEN 'ERROR' THEN
      IF p_data ? 'cl_evidence' THEN
        PERFORM public.swl_v57_defensive_error_with_cl(g.id,g.version,p_action,p_batter_id,p_data);
      ELSE
        PERFORM public.swl_v57_defensive_error(g.id,g.version,p_action,p_batter_id,p_data);
      END IF;
    WHEN 'HIT_WITH_OUT' THEN
      event_type := 'HIT';
      PERFORM public.swl_v57_batted_ball(g.id,g.version,p_action,p_batter_id,p_data);
    ELSE
      PERFORM public.swl_v56_special_play(g.id,g.version,p_action,p_batter_id,p_data);
  END CASE;

  SELECT e.* INTO STRICT event FROM public.swl_game_events e
    WHERE e.game_id=g.id AND e.version=g.version+1 AND e.actor_id=actor
      AND e.event_type::text=event_type FOR UPDATE;
  actual_outs := coalesce((event.event_data->>'outs_added')::integer,
    (event.event_data->>'outs')::integer,
    CASE event_type WHEN 'DOUBLE_PLAY' THEN 2 WHEN 'OUT' THEN 1
      WHEN 'RUNNER_OUT' THEN 1 WHEN 'SACRIFICE_FLY' THEN 1 ELSE 0 END);
  IF putouts > actual_outs OR
    (actual_outs = 0 AND EXISTS (
      SELECT FROM jsonb_array_elements(p_credits) c WHERE c->'assist'='true'::jsonb
    )) OR jsonb_typeof(event.event_data) IS DISTINCT FROM 'object'
    OR event.event_data ? 'fielding_credits' THEN
    RAISE EXCEPTION 'SWL_V59_FIELDING_EVENT_MISMATCH' USING ERRCODE = '22023';
  END IF;

  UPDATE public.swl_game_events e
    SET event_data = e.event_data || jsonb_build_object('fielding_credits', p_credits)
    WHERE e.id=event.id;
  RETURN jsonb_build_object('game_id',g.id,'version',event.version);
END;
$function$;

REVOKE ALL ON FUNCTION public.swl_v59_record_fielding_play(uuid,bigint,text,uuid,jsonb,jsonb)
  FROM PUBLIC, anon, authenticated;
CREATE TABLE swl_private.v59_public_player (
  player_id uuid PRIMARY KEY REFERENCES public.players(id) ON DELETE CASCADE,
  listed boolean NOT NULL DEFAULT false
);

ALTER TABLE swl_private.v59_public_player ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE swl_private.v59_public_player FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.swl_v59_set_public_player(p_listed boolean) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  player uuid;
BEGIN
  SELECT i.player_id INTO player
    FROM swl_private.player_identity i WHERE i.account_id = auth.uid() FOR SHARE;
  IF player IS NULL OR p_listed IS NULL THEN
    RAISE EXCEPTION 'SWL_V59_PLAYER_LINK_REQUIRED' USING ERRCODE = '42501';
  END IF;
  INSERT INTO swl_private.v59_public_player (player_id, listed) VALUES (player, p_listed)
    ON CONFLICT (player_id) DO UPDATE SET listed = EXCLUDED.listed;
  RETURN p_listed;
END;
$function$;

CREATE FUNCTION public.swl_v59_public_players(p_term text DEFAULT NULL, p_player_id uuid DEFAULT NULL)
RETURNS TABLE (id uuid, name text, code text, number text, primary_position text,
  secondary_position text, photo_url text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
  SELECT p.id, concat_ws(' ', p.first_name, p.last_name),
         p.universal_id::text, p.jersey_number::text, p.primary_position::text,
         to_jsonb(p)->>'secondary_position',
         CASE WHEN to_jsonb(p)->>'photo_url' ~ '^https://[^/@[:space:]?#]+(/[^[:space:]?#]*)?$'
              THEN to_jsonb(p)->>'photo_url' END
  FROM public.players p
  JOIN swl_private.v59_public_player visible ON visible.player_id=p.id AND visible.listed
  WHERE auth.uid() IS NOT NULL
    AND ((p_player_id IS NOT NULL AND p.id=p_player_id)
      OR (p_player_id IS NULL AND char_length(btrim(p_term)) BETWEEN 2 AND 100
        AND (strpos(lower(concat_ws(' ', p.first_name,p.last_name)), lower(btrim(p_term))) > 0
          OR upper(p.universal_id::text) = upper(btrim(p_term)))))
  ORDER BY lower(concat_ws(' ',p.first_name,p.last_name)), p.id
  LIMIT 25
$function$;

REVOKE ALL ON FUNCTION public.swl_v59_set_public_player(boolean),
  public.swl_v59_public_players(text,uuid) FROM PUBLIC, anon, authenticated;

CREATE TABLE swl_private.v59_sponsor_campaign (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL CHECK (length(btrim(name)) BETWEEN 1 AND 120),
  image_url text NOT NULL CHECK (image_url ~ '^https://[^/@[:space:]]+(/|$)'),
  website text CHECK (website ~ '^https://[^/@[:space:]]+(/|$)'),
  contact_url text CHECK (contact_url ~ '^https://[^/@[:space:]]+(/|$)'),
  whatsapp text CHECK (whatsapp ~ '^[1-9][0-9]{7,14}$'),
  phone text CHECK (phone ~ '^[1-9][0-9]{7,14}$'),
  enabled boolean NOT NULL DEFAULT false,
  starts_at timestamptz NOT NULL,
  ends_at timestamptz NOT NULL CHECK (ends_at > starts_at),
  team_id uuid REFERENCES public.teams(id),
  revision integer NOT NULL DEFAULT 0 CHECK (revision >= 0),
  CHECK (num_nonnulls(website, contact_url, whatsapp, phone) > 0)
);

ALTER TABLE swl_private.v59_sponsor_campaign ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE swl_private.v59_sponsor_campaign FROM PUBLIC, anon, authenticated;

CREATE TABLE swl_private.v59_ad_admin (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE
);
ALTER TABLE swl_private.v59_ad_admin ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE swl_private.v59_ad_admin FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.swl_v59_sponsor_campaigns(p_teams uuid[] DEFAULT '{}')
RETURNS TABLE (name text, image text, destination text, website text, whatsapp text,
  phone text, starts timestamptz, ends timestamptz, enabled boolean, scope text, target uuid)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
  SELECT c.name, c.image_url, c.contact_url, c.website, c.whatsapp, c.phone,
    c.starts_at, c.ends_at, c.enabled,
    CASE WHEN c.team_id IS NULL THEN 'general' ELSE 'team' END, c.team_id
  FROM swl_private.v59_sponsor_campaign c
  WHERE auth.uid() IS NOT NULL AND c.enabled
    AND c.starts_at <= now() AND c.ends_at > now()
    AND (c.team_id IS NULL OR (cardinality(p_teams) <= 2 AND c.team_id = ANY(p_teams)))
  ORDER BY (c.team_id IS NOT NULL) DESC, c.starts_at DESC, c.id
  LIMIT 10
$function$;

CREATE FUNCTION public.swl_v59_manage_sponsor(
  p_id uuid DEFAULT NULL, p_revision integer DEFAULT NULL, p_data jsonb DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  campaign swl_private.v59_sponsor_campaign%ROWTYPE;
BEGIN
  IF NOT EXISTS (SELECT FROM swl_private.v59_ad_admin a WHERE a.user_id=auth.uid()) THEN
    RAISE EXCEPTION 'SWL_V59_BACKOFFICE_REQUIRED' USING ERRCODE = '42501';
  END IF;
  IF p_data IS NULL THEN
    RETURN coalesce((SELECT jsonb_agg(to_jsonb(c) ORDER BY c.starts_at DESC, c.id)
      FROM swl_private.v59_sponsor_campaign c),'[]'::jsonb);
  END IF;
  IF jsonb_typeof(p_data) <> 'object' OR jsonb_typeof(p_data->'enabled') IS DISTINCT FROM 'boolean' THEN
    RAISE EXCEPTION 'SWL_V59_CAMPAIGN_INVALID' USING ERRCODE = '22023';
  END IF;
  IF p_id IS NOT NULL THEN
    SELECT c.* INTO STRICT campaign FROM swl_private.v59_sponsor_campaign c WHERE c.id=p_id FOR UPDATE;
    IF campaign.revision IS DISTINCT FROM p_revision THEN
      RAISE EXCEPTION 'SWL_V59_CAMPAIGN_CHANGED' USING ERRCODE = '40001';
    END IF;
  END IF;
  INSERT INTO swl_private.v59_sponsor_campaign
    (id,name,image_url,website,contact_url,whatsapp,phone,enabled,starts_at,ends_at,team_id,revision)
  VALUES (coalesce(p_id,gen_random_uuid()),btrim(p_data->>'name'),btrim(p_data->>'image_url'),
    nullif(btrim(p_data->>'website'),''),nullif(btrim(p_data->>'contact_url'),''),
    nullif(btrim(p_data->>'whatsapp'),''),nullif(btrim(p_data->>'phone'),''),
    (p_data->>'enabled')::boolean,(p_data->>'starts_at')::timestamptz,
    (p_data->>'ends_at')::timestamptz,nullif(p_data->>'team_id','')::uuid,
    CASE WHEN p_id IS NULL THEN 0 ELSE campaign.revision+1 END)
  ON CONFLICT (id) DO UPDATE SET
    name=excluded.name,image_url=excluded.image_url,website=excluded.website,
    contact_url=excluded.contact_url,whatsapp=excluded.whatsapp,phone=excluded.phone,
    enabled=excluded.enabled,starts_at=excluded.starts_at,ends_at=excluded.ends_at,
    team_id=excluded.team_id,revision=excluded.revision
  RETURNING * INTO campaign;
  RETURN to_jsonb(campaign);
END;
$function$;

REVOKE ALL ON FUNCTION public.swl_v59_sponsor_campaigns(uuid[]),
  public.swl_v59_manage_sponsor(uuid,integer,jsonb) FROM PUBLIC, anon, authenticated;

-- El borrador termina en ROLLBACK y deja las RPC sin acceso externo.
-- Antes de activar: componer la vista con la RPC autorizada de Box Score,
-- validar permisos por rol, publicación de estadísticas, y administrar campañas
-- desde un servicio autenticado con autorización Backoffice propia.
ROLLBACK;
