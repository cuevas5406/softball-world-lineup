-- CANDIDATA V5.9. No instalar sin cotejo y autorización independiente.
BEGIN;
ALTER TABLE public.swl_v56_challenges
  ADD COLUMN swl_double_id uuid,
  ADD COLUMN swl_double_number smallint,
  ADD COLUMN swl_double_auto_previous_at timestamptz,
  ADD COLUMN swl_double_auto_released_at timestamptz,
  ADD CONSTRAINT swl_double_number_valid CHECK (
    (swl_double_id IS NULL AND swl_double_number IS NULL) OR
    (swl_double_id IS NOT NULL AND swl_double_number IN (1,2) AND swl_double_number IS NOT NULL));
CREATE UNIQUE INDEX swl_double_slot_unique
  ON public.swl_v56_challenges(swl_double_id,swl_double_number)
  WHERE swl_double_id IS NOT NULL;

CREATE TABLE swl_private.v59_double_request (
  id uuid PRIMARY KEY,
  actor uuid NOT NULL,
  home uuid NOT NULL REFERENCES public.teams(id),
  away uuid NOT NULL REFERENCES public.teams(id),
  first_start timestamptz NOT NULL,
  stadium text,
  stadium_id uuid,
  first_challenge uuid NOT NULL UNIQUE REFERENCES public.swl_v56_challenges(id),
  second_challenge uuid NOT NULL UNIQUE REFERENCES public.swl_v56_challenges(id),
  CHECK (home<>away AND first_challenge<>second_challenge)
);
ALTER TABLE swl_private.v59_double_request ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.v59_double_request FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.swl_v59_send_double_challenge(
  p_request_id uuid,p_home_team_id uuid,p_away_team_id uuid,
  p_scheduled_at timestamptz,p_stadium text,p_stadium_id uuid
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE a public.swl_v56_challenges%ROWTYPE; b public.swl_v56_challenges%ROWTYPE;
  old swl_private.v59_double_request%ROWTYPE; actor uuid:=auth.uid();
BEGIN
  IF actor IS NULL OR public.swl_can_manage_roster(p_home_team_id) IS NOT TRUE THEN
    RAISE EXCEPTION 'DOUBLE_ACCESS' USING ERRCODE='42501';
  END IF;
  IF p_request_id IS NULL OR p_home_team_id IS NULL OR p_away_team_id IS NULL
    OR p_home_team_id=p_away_team_id OR p_scheduled_at IS NULL THEN
    RAISE EXCEPTION 'DOUBLE_INVALID' USING ERRCODE='22023';
  END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_request_id::text,0));
  SELECT * INTO old FROM swl_private.v59_double_request WHERE id=p_request_id;
  IF FOUND THEN
    IF (old.actor,old.home,old.away,old.first_start,old.stadium,old.stadium_id)
      IS DISTINCT FROM (actor,p_home_team_id,p_away_team_id,p_scheduled_at,p_stadium,p_stadium_id) THEN
      RAISE EXCEPTION 'DOUBLE_REQUEST_CONFLICT' USING ERRCODE='22023';
    END IF;
    RETURN jsonb_build_object('first',old.first_challenge,'second',old.second_challenge);
  END IF;
  IF p_scheduled_at<=now() THEN RAISE EXCEPTION 'DOUBLE_START_INVALID' USING ERRCODE='22023'; END IF;
  IF p_stadium_id IS NULL THEN
    a:=public.swl_v56_send_challenge(p_home_team_id,p_away_team_id,NULL,p_scheduled_at,p_stadium);
    b:=public.swl_v56_send_challenge(p_home_team_id,p_away_team_id,NULL,p_scheduled_at+interval '3 hours',p_stadium);
  ELSE
    a:=public.swl_pf_send_challenge_at_stadium(p_home_team_id,p_away_team_id,NULL,p_scheduled_at,p_stadium_id);
    b:=public.swl_pf_send_challenge_at_stadium(p_home_team_id,p_away_team_id,NULL,p_scheduled_at+interval '3 hours',p_stadium_id);
  END IF;
  IF a.id IS NULL OR b.id IS NULL OR a.id=b.id THEN RAISE EXCEPTION 'DOUBLE_INCOMPLETE'; END IF;
  INSERT INTO swl_private.v59_double_request VALUES
    (p_request_id,actor,p_home_team_id,p_away_team_id,p_scheduled_at,p_stadium,p_stadium_id,a.id,b.id);
  UPDATE public.swl_v56_challenges SET swl_double_id=p_request_id,
    swl_double_number=CASE WHEN id=a.id THEN 1 ELSE 2 END WHERE id IN(a.id,b.id);
  RETURN jsonb_build_object('first',a.id,'second',b.id);
END $$;
REVOKE ALL ON FUNCTION public.swl_v59_send_double_challenge(uuid,uuid,uuid,timestamptz,text,uuid)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_send_double_challenge(uuid,uuid,uuid,timestamptz,text,uuid)
  TO authenticated;

-- The existing notice trigger emits CHANGE and reschedules reminders when an
-- accepted challenge changes scheduled_at. No separate push or fan list.
CREATE FUNCTION swl_private.v59_double_early_release() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE first_challenge public.swl_v56_challenges%ROWTYPE;
  second_challenge public.swl_v56_challenges%ROWTYPE;
  was_ko boolean; is_ko boolean; reopened boolean; second_started boolean;
BEGIN
  was_ko:=coalesce(OLD.status IN ('FINAL','OFFICIAL') AND OLD.swl_finish_reason IN ('Knockout','Súper knockout'),false);
  is_ko:=coalesce(NEW.status IN ('FINAL','OFFICIAL') AND NEW.swl_finish_reason IN ('Knockout','Súper knockout'),false);
  reopened:=OLD.status IN ('FINAL','OFFICIAL') AND NEW.status NOT IN ('FINAL','OFFICIAL');
  IF was_ko=is_ko AND NOT reopened THEN RETURN NEW; END IF;
  SELECT * INTO first_challenge FROM public.swl_v56_challenges
    WHERE game_id=NEW.id AND swl_double_number=1 AND status='ACCEPTED';
  IF NOT FOUND THEN RETURN NEW; END IF;
  -- Serialize first-game reopening and the second-game start. Do not acquire
  -- a second game row lock: the other transition might already own it.
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(first_challenge.swl_double_id::text,1));
  SELECT * INTO second_challenge FROM public.swl_v56_challenges c
    WHERE c.swl_double_id=first_challenge.swl_double_id AND c.swl_double_number=2 FOR UPDATE;
  IF NOT FOUND THEN RETURN NEW; END IF;
  SELECT EXISTS(SELECT FROM public.swl_live_games g WHERE g.id=second_challenge.game_id
       AND g.status IN ('IN_PROGRESS','FINAL','OFFICIAL')) INTO second_started;
  IF reopened AND second_started THEN
    RAISE EXCEPTION 'SWL_DOUBLE_SECOND_ALREADY_STARTED' USING ERRCODE='55000';
  END IF;
  IF was_ko AND NOT is_ko THEN
    -- Restore only an automatic advance still untouched by subsequent scheduling.
    -- Never override a manager's unrelated rescheduling or a started game.
    IF NOT second_started AND second_challenge.status='ACCEPTED'
       AND second_challenge.swl_double_auto_released_at IS NOT NULL
       AND second_challenge.scheduled_at IS NOT DISTINCT FROM second_challenge.swl_double_auto_released_at THEN
      UPDATE public.swl_v56_challenges SET scheduled_at=swl_double_auto_previous_at,
        swl_double_auto_previous_at=NULL,swl_double_auto_released_at=NULL
      WHERE id=second_challenge.id;
    END IF;
    RETURN NEW;
  END IF;
  IF is_ko AND NOT was_ko THEN
    UPDATE public.swl_v56_challenges c SET scheduled_at=now(),
      swl_double_auto_previous_at=c.scheduled_at,swl_double_auto_released_at=now()
     WHERE c.id=second_challenge.id AND c.status='ACCEPTED' AND c.scheduled_at>now()
      AND (c.game_id IS NULL OR EXISTS(SELECT FROM public.swl_live_games g
        WHERE g.id=c.game_id AND g.status='SCHEDULED' AND g.swl_cancel_requested_by IS NULL));
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER swl_v59_double_early_release AFTER UPDATE OF status,swl_finish_reason
  ON public.swl_live_games FOR EACH ROW EXECUTE FUNCTION swl_private.v59_double_early_release();

-- If the second challenge was still awaiting acceptance at knockout, its
-- acceptance resolves the current first-game state before the notice trigger.
CREATE FUNCTION swl_private.v59_double_accept_release() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
  IF NEW.swl_double_number=2 AND NEW.status='ACCEPTED' AND OLD.status IS DISTINCT FROM NEW.status
    AND NEW.scheduled_at>now() AND EXISTS(
      SELECT FROM public.swl_v56_challenges c JOIN public.swl_live_games g ON g.id=c.game_id
      WHERE c.swl_double_id=NEW.swl_double_id AND c.swl_double_number=1 AND c.status='ACCEPTED'
        AND g.status IN ('FINAL','OFFICIAL') AND g.swl_finish_reason IN ('Knockout','Súper knockout')) THEN
    NEW.swl_double_auto_previous_at:=NEW.scheduled_at;
    NEW.swl_double_auto_released_at:=now();
    NEW.scheduled_at:=now();
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER swl_v59_double_accept_release BEFORE UPDATE OF status
  ON public.swl_v56_challenges FOR EACH ROW EXECUTE FUNCTION swl_private.v59_double_accept_release();

-- Do not allow the second game to start while the first is still active or
-- missing. A cancelled first is deliberately excluded pending cancellation rules.
CREATE FUNCTION swl_private.v59_double_start_guard() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE pair_id uuid;
BEGIN
  IF OLD.status='SCHEDULED' AND NEW.status='IN_PROGRESS' THEN
    SELECT swl_double_id INTO pair_id FROM public.swl_v56_challenges
      WHERE game_id=OLD.id AND swl_double_number=2;
    IF pair_id IS NOT NULL THEN
      PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(pair_id::text,1));
    END IF;
    IF pair_id IS NOT NULL AND NOT EXISTS(
      SELECT FROM public.swl_v56_challenges c JOIN public.swl_live_games g ON g.id=c.game_id
      WHERE c.swl_double_id=pair_id AND c.swl_double_number=1 AND c.status='ACCEPTED'
        AND g.status IN ('FINAL','OFFICIAL')) THEN
      RAISE EXCEPTION 'SWL_DOUBLE_FIRST_NOT_FINISHED';
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER swl_v59_double_start_guard BEFORE UPDATE OF status
  ON public.swl_live_games FOR EACH ROW EXECUTE FUNCTION swl_private.v59_double_start_guard();
REVOKE ALL ON FUNCTION swl_private.v59_double_early_release(),swl_private.v59_double_accept_release(),
  swl_private.v59_double_start_guard() FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
