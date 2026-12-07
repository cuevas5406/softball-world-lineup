BEGIN;
SET LOCAL lock_timeout = '5s';

CREATE FUNCTION swl_private.v59_credit_catcher_on_strikeout()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  receiver uuid;
  count_receivers integer;
BEGIN
  -- Use the original half-inning from the event, including the third out.
  SELECT count(*), min(p.key)::uuid INTO count_receivers, receiver
  FROM public.swl_live_games g
  JOIN public.swl_game_lineups l ON l.game_id = g.id
    AND l.team_id = CASE WHEN NEW.is_top THEN g.home_team_id ELSE g.away_team_id END
  CROSS JOIN LATERAL jsonb_each_text(l.defensive_positions) AS p(key, position)
  WHERE g.id = NEW.game_id AND p.position = 'C';
  IF count_receivers = 1 THEN
    INSERT INTO swl_private.v59_fielding_event(event_id, credits)
    VALUES (NEW.id, jsonb_build_array(jsonb_build_object(
      'player_id', receiver, 'position', 'C', 'putouts', 1, 'assist', false, 'errors', 0
    ))) ON CONFLICT (event_id) DO NOTHING;
  END IF;
  RETURN NEW;
END
$function$;

REVOKE ALL ON FUNCTION swl_private.v59_credit_catcher_on_strikeout()
  FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER swl_v59_credit_catcher_on_strikeout
AFTER INSERT ON public.swl_game_events FOR EACH ROW
WHEN (NEW.event_type = 'STRIKE' AND NEW.is_top IS NOT NULL
      AND NEW.event_data -> 'plate_appearance_completed' = 'true'::jsonb)
EXECUTE FUNCTION swl_private.v59_credit_catcher_on_strikeout();

COMMIT;
