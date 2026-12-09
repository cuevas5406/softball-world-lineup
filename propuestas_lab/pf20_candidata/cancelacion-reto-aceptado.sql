-- PF-20: candidata parcial, NO AUTORIZADA PARA LAB.
-- Solo retos ACCEPTED sin partido vinculado. Cotejar contrato real, avisos
-- y disparadores antes de aprobar; no sustituye la cancelacion V5.7.
BEGIN;
SET LOCAL lock_timeout = '5s';
CREATE TABLE swl_private.pf20_cancel_request (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  challenge_id uuid NOT NULL REFERENCES public.swl_v56_challenges(id),
  home_team_id uuid NOT NULL,
  away_team_id uuid NOT NULL,
  scheduled_at timestamptz NOT NULL,
  stadium text NOT NULL,
  requester_team uuid NOT NULL CHECK (requester_team = home_team_id OR requester_team = away_team_id),
  requester_user uuid NOT NULL,
  requested_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  decision text NOT NULL DEFAULT 'PENDING' CHECK (decision IN ('PENDING','APPROVED','REJECTED','INVALIDATED')),
  decided_by uuid,
  decided_at timestamptz
);
CREATE UNIQUE INDEX pf20_one_pending_cancel ON swl_private.pf20_cancel_request(challenge_id)
  WHERE decision = 'PENDING';
ALTER TABLE swl_private.pf20_cancel_request ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf20_cancel_request FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION swl_private.pf20_guard_challenge_cancel() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $guard$
BEGIN
  IF OLD.status = 'ACCEPTED' AND OLD.game_id IS NULL AND NEW.status = 'CANCELLED' THEN
    IF NOT EXISTS (
      SELECT 1 FROM swl_private.pf20_cancel_request q
      WHERE q.challenge_id = OLD.id AND q.decision = 'APPROVED'
        AND q.home_team_id = OLD.home_team_id AND q.away_team_id = OLD.away_team_id
        AND q.scheduled_at = OLD.scheduled_at AND q.stadium = OLD.stadium
        AND q.decided_by = auth.uid()
        AND q.requester_user <> auth.uid()
    ) THEN RAISE EXCEPTION 'PF20_DOUBLE_APPROVAL_REQUIRED' USING ERRCODE = '42501'; END IF;
  END IF;
  IF ROW(OLD.status, OLD.game_id, OLD.home_team_id, OLD.away_team_id, OLD.scheduled_at, OLD.stadium)
     IS DISTINCT FROM ROW(NEW.status, NEW.game_id, NEW.home_team_id, NEW.away_team_id, NEW.scheduled_at, NEW.stadium) THEN
    UPDATE swl_private.pf20_cancel_request SET decision = 'INVALIDATED',
      decided_at = clock_timestamp()
      WHERE challenge_id = OLD.id AND decision = 'PENDING';
  END IF;
  RETURN NEW;
END
$guard$;
REVOKE ALL ON FUNCTION swl_private.pf20_guard_challenge_cancel() FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER pf20_guard_challenge_cancel BEFORE UPDATE ON public.swl_v56_challenges
  FOR EACH ROW EXECUTE FUNCTION swl_private.pf20_guard_challenge_cancel();

CREATE FUNCTION public.swl_pf20_challenge_cancel(p_challenge uuid, p_team uuid,
  p_action text, p_request uuid DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $rpc$
DECLARE
  c public.swl_v56_challenges%ROWTYPE;
  q swl_private.pf20_cancel_request%ROWTYPE;
  actor uuid := auth.uid();
BEGIN
  IF actor IS NULL OR public.swl_can_manage_roster(p_team) IS NOT TRUE THEN
    RAISE EXCEPTION 'PF20_ACCESS' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO c FROM public.swl_v56_challenges WHERE id = p_challenge FOR UPDATE;
  IF NOT FOUND OR p_team IS NULL OR (p_team IS DISTINCT FROM c.home_team_id AND p_team IS DISTINCT FROM c.away_team_id)
     OR c.status <> 'ACCEPTED' OR c.game_id IS NOT NULL OR c.away_team_id IS NULL THEN
    RAISE EXCEPTION 'PF20_UNAVAILABLE' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO q FROM swl_private.pf20_cancel_request
    WHERE challenge_id = c.id AND decision = 'PENDING' FOR UPDATE;
  IF p_action = 'request' THEN
    IF q.id IS NOT NULL THEN
      IF q.requester_team <> p_team OR q.requester_user <> actor THEN
        RAISE EXCEPTION 'PF20_PENDING' USING ERRCODE = '22023';
      END IF;
    ELSE
      INSERT INTO swl_private.pf20_cancel_request(challenge_id,home_team_id,away_team_id,scheduled_at,stadium,requester_team,requester_user)
        VALUES(c.id,c.home_team_id,c.away_team_id,c.scheduled_at,c.stadium,p_team,actor) RETURNING * INTO q;
    END IF;
  ELSIF p_action = 'read' THEN
    IF q.id IS NULL THEN RETURN NULL; END IF;
  ELSIF p_action IN ('approve','reject') THEN
    IF q.id IS NULL OR p_request IS DISTINCT FROM q.id OR q.requester_team = p_team OR q.requester_user = actor
      OR ROW(q.home_team_id,q.away_team_id,q.scheduled_at,q.stadium)
         IS DISTINCT FROM ROW(c.home_team_id,c.away_team_id,c.scheduled_at,c.stadium) THEN
      RAISE EXCEPTION 'PF20_STALE_OR_SELF' USING ERRCODE = '42501';
    END IF;
    UPDATE swl_private.pf20_cancel_request SET decision = CASE WHEN p_action = 'approve' THEN 'APPROVED' ELSE 'REJECTED' END,
      decided_by = actor, decided_at = clock_timestamp() WHERE id = q.id RETURNING * INTO q;
    IF p_action = 'approve' THEN
      UPDATE public.swl_v56_challenges SET status = 'CANCELLED' WHERE id = c.id;
    END IF;
  ELSE
    RAISE EXCEPTION 'PF20_ACTION' USING ERRCODE = '22023';
  END IF;
  RETURN jsonb_build_object('request_id',q.id,'requester_team',q.requester_team,'decision',q.decision);
END
$rpc$;
REVOKE ALL ON FUNCTION public.swl_pf20_challenge_cancel(uuid,uuid,text,uuid) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf20_challenge_cancel(uuid,uuid,text,uuid) TO authenticated;
-- Integracion con el emisor V5.9 existente (sin nuevo cron).
CREATE FUNCTION swl_private.pf20_cancel_notice() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $notice$
DECLARE target uuid;
BEGIN
  IF TG_OP = 'INSERT' THEN
    target := CASE WHEN NEW.requester_team = NEW.home_team_id THEN NEW.away_team_id ELSE NEW.home_team_id END;
    PERFORM swl_private.v59_notice_emit(NEW.id::text || ':pf20:request',
      'CANCEL_REQUEST','Solicitud de cancelación','Consulta la Agenda para responder.',
      NEW.home_team_id,NEW.away_team_id,NULL::uuid,NEW.challenge_id,true,target);
  ELSIF NEW.decision IS DISTINCT FROM OLD.decision THEN
    UPDATE swl_private.v59_notice_inbox SET invalidated_at = clock_timestamp()
      WHERE challenge_id = NEW.challenge_id AND event_key = NEW.id::text || ':pf20:request'
        AND invalidated_at IS NULL;
    IF NEW.decision = 'REJECTED' THEN
      PERFORM swl_private.v59_notice_emit(NEW.id::text || ':pf20:rejected',
        'CANCEL_REQUEST','Cancelación rechazada','El encuentro sigue confirmado.',
        NEW.home_team_id,NEW.away_team_id,NULL::uuid,NEW.challenge_id,true,NEW.requester_team);
    ELSIF NEW.decision = 'APPROVED' THEN
      UPDATE swl_private.v59_notice_inbox SET invalidated_at = clock_timestamp()
        WHERE challenge_id = NEW.challenge_id AND kind IN ('CONFIRMED','REMINDER','CHANGE','LINEUP')
          AND invalidated_at IS NULL;
      -- El trigger V5.9 de retos emite CANCELLED y retira recordatorios.
    END IF;
  END IF;
  RETURN NEW;
END
$notice$;
REVOKE ALL ON FUNCTION swl_private.pf20_cancel_notice() FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER pf20_cancel_notice AFTER INSERT OR UPDATE OF decision ON swl_private.pf20_cancel_request
  FOR EACH ROW EXECUTE FUNCTION swl_private.pf20_cancel_notice();
COMMIT;
