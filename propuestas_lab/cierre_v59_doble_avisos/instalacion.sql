BEGIN;
SET LOCAL lock_timeout = '5s';

-- Independent of the rescheduling trigger: even if the scheduled hour has
-- already passed, the first game's completion makes the second available.
CREATE FUNCTION swl_private.v59_double_ready_emit(p_first uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE first_game public.swl_live_games%ROWTYPE;
  second_challenge public.swl_v56_challenges%ROWTYPE;
BEGIN
  SELECT g.* INTO first_game FROM public.swl_live_games g
    WHERE g.id=p_first AND g.status IN ('FINAL','OFFICIAL');
  IF NOT FOUND THEN RETURN; END IF;
  SELECT b.* INTO second_challenge
    FROM public.swl_v56_challenges a JOIN public.swl_v56_challenges b
      ON a.swl_double_id=b.swl_double_id AND b.swl_double_number=2
    WHERE a.game_id=p_first AND a.swl_double_number=1 AND a.status='ACCEPTED'
    FOR UPDATE OF b;
  -- Serialize against acceptance even when the second is still pending in
  -- the initial statement snapshot. Do not lock either game row here.
  IF NOT FOUND OR second_challenge.status IS DISTINCT FROM 'ACCEPTED' THEN RETURN; END IF;
  IF second_challenge.game_id IS NOT NULL AND NOT EXISTS(
    SELECT FROM public.swl_live_games g WHERE g.id=second_challenge.game_id
    AND g.status='SCHEDULED' AND g.swl_cancel_requested_by IS NULL)
  THEN RETURN; END IF;
  -- Reuse the existing recipient, preferences and push delivery pipeline.
  -- A single notice per available interval; signing never duplicates it.
  IF EXISTS (SELECT FROM swl_private.v59_notice_inbox n
      WHERE n.challenge_id=second_challenge.id
      AND n.event_key LIKE second_challenge.id::text||':double-ready:%'
      AND n.invalidated_at IS NULL) THEN RETURN; END IF;
  PERFORM swl_private.v59_notice_emit(
    second_challenge.id||':double-ready:'||gen_random_uuid(),'CHANGE',
    'Segundo partido disponible','Finalizó el primer partido de la doble jornada. Consulta Agenda.',
    second_challenge.home_team_id,second_challenge.away_team_id,
    second_challenge.game_id,second_challenge.id);
END $$;

CREATE FUNCTION swl_private.v59_double_ready_game() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
  IF OLD.status NOT IN ('FINAL','OFFICIAL') AND NEW.status IN ('FINAL','OFFICIAL') THEN
    PERFORM swl_private.v59_double_ready_emit(NEW.id);
  ELSIF OLD.status IN ('FINAL','OFFICIAL') AND NEW.status NOT IN ('FINAL','OFFICIAL') THEN
    UPDATE swl_private.v59_notice_inbox n SET invalidated_at=now()
    FROM public.swl_v56_challenges a JOIN public.swl_v56_challenges b
      ON a.swl_double_id=b.swl_double_id AND b.swl_double_number=2
    WHERE a.game_id=NEW.id AND a.swl_double_number=1 AND n.challenge_id=b.id
      AND n.event_key LIKE b.id::text||':double-ready:%' AND n.invalidated_at IS NULL;
  END IF;
  RETURN NEW;
END $$;

CREATE FUNCTION swl_private.v59_double_ready_accept() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE first_id uuid;
BEGIN
  IF NEW.swl_double_number=2 AND NEW.status='ACCEPTED' AND OLD.status IS DISTINCT FROM NEW.status THEN
    SELECT a.game_id INTO first_id FROM public.swl_v56_challenges a
      WHERE a.swl_double_id=NEW.swl_double_id AND a.swl_double_number=1 AND a.status='ACCEPTED';
    IF first_id IS NOT NULL THEN PERFORM swl_private.v59_double_ready_emit(first_id); END IF;
  END IF;
  RETURN NEW;
END $$;

CREATE TRIGGER swl_v59_double_ready_game AFTER UPDATE OF status ON public.swl_live_games
FOR EACH ROW EXECUTE FUNCTION swl_private.v59_double_ready_game();
CREATE TRIGGER swl_v59_double_ready_accept AFTER UPDATE OF status ON public.swl_v56_challenges
FOR EACH ROW EXECUTE FUNCTION swl_private.v59_double_ready_accept();
REVOKE ALL ON FUNCTION swl_private.v59_double_ready_emit(uuid),
  swl_private.v59_double_ready_game(),swl_private.v59_double_ready_accept()
FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
