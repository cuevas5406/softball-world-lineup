BEGIN;
SET LOCAL lock_timeout='5s';
-- Guard the legacy Agenda RPC as well as any other direct status transition.
CREATE TABLE swl_private.pf_challenge_cancel (
  challenge_id uuid PRIMARY KEY REFERENCES public.swl_v56_challenges(id),
  requester_team uuid NOT NULL REFERENCES public.teams(id),
  requester_account uuid NOT NULL,
  revision bigint NOT NULL DEFAULT 1,
  state text NOT NULL CHECK (state IN ('PENDING','ACCEPTED','REJECTED')),
  requested_at timestamptz NOT NULL DEFAULT now(),
  decided_by uuid,
  decided_at timestamptz
);
CREATE TABLE swl_private.pf_challenge_cancel_audit (
  challenge_id uuid NOT NULL REFERENCES public.swl_v56_challenges(id),
  revision bigint NOT NULL,
  action text NOT NULL CHECK (action IN ('request','accept','reject')),
  account uuid NOT NULL,
  team uuid NOT NULL,
  recorded_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY(challenge_id,revision,action)
);
ALTER TABLE swl_private.pf_challenge_cancel ENABLE ROW LEVEL SECURITY;
ALTER TABLE swl_private.pf_challenge_cancel_audit ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf_challenge_cancel,swl_private.pf_challenge_cancel_audit
 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION swl_private.pf_challenge_cancel_guard() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $guard$
BEGIN
  IF OLD.status='ACCEPTED' AND OLD.game_id IS NULL AND NEW.status='CANCELLED'
    AND NOT EXISTS (
      SELECT FROM swl_private.pf_challenge_cancel a WHERE a.challenge_id=OLD.id
        AND a.state='ACCEPTED' AND a.decided_by=auth.uid()
    ) THEN
    RAISE EXCEPTION 'PF_CANCEL_DUAL_APPROVAL_REQUIRED' USING ERRCODE='42501';
  END IF;
  IF OLD.game_id IS NULL AND NEW.game_id IS NOT NULL AND EXISTS (
    SELECT FROM swl_private.pf_challenge_cancel a WHERE a.challenge_id=OLD.id AND a.state='PENDING'
  ) THEN
    RAISE EXCEPTION 'PF_CANCEL_PENDING' USING ERRCODE='55000';
  END IF;
  RETURN NEW;
END
$guard$;
REVOKE ALL ON FUNCTION swl_private.pf_challenge_cancel_guard() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER pf_challenge_cancel_guard BEFORE UPDATE ON public.swl_v56_challenges
 FOR EACH ROW EXECUTE FUNCTION swl_private.pf_challenge_cancel_guard();

CREATE FUNCTION public.swl_pf_challenge_cancel(p_challenge uuid,p_team uuid,
 p_action text DEFAULT 'read',p_revision bigint DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $rpc$
DECLARE
 c public.swl_v56_challenges%ROWTYPE;
 a swl_private.pf_challenge_cancel%ROWTYPE;
 actor uuid:=auth.uid();
BEGIN
 SELECT * INTO c FROM public.swl_v56_challenges WHERE id=p_challenge FOR UPDATE;
 IF NOT FOUND OR actor IS NULL OR p_team IS NULL OR c.away_team_id IS NULL
   OR p_team NOT IN(c.home_team_id,c.away_team_id)
   OR public.swl_can_manage_roster(p_team) IS NOT TRUE
 THEN RAISE EXCEPTION 'PF_CANCEL_ACCESS' USING ERRCODE='42501'; END IF;
 SELECT * INTO a FROM swl_private.pf_challenge_cancel WHERE challenge_id=c.id;
 IF p_action='read' THEN
   RETURN jsonb_build_object('state',a.state,'revision',a.revision,
     'requester_team',a.requester_team,'available',c.status='ACCEPTED' AND c.game_id IS NULL);
 END IF;
 IF c.status<>'ACCEPTED' OR c.game_id IS NOT NULL
 THEN RAISE EXCEPTION 'PF_CANCEL_UNAVAILABLE' USING ERRCODE='55000'; END IF;
 IF p_action='request' THEN
   IF a.state='PENDING' OR p_revision IS DISTINCT FROM coalesce(a.revision,0)
   THEN RAISE EXCEPTION 'PF_CANCEL_STALE' USING ERRCODE='40001'; END IF;
   INSERT INTO swl_private.pf_challenge_cancel(challenge_id,requester_team,requester_account,state)
     VALUES(c.id,p_team,actor,'PENDING')
     ON CONFLICT(challenge_id) DO UPDATE SET requester_team=p_team,requester_account=actor,
       state='PENDING',revision=pf_challenge_cancel.revision+1,requested_at=now(),
       decided_by=NULL,decided_at=NULL RETURNING * INTO a;
 ELSIF p_action IN ('accept','reject') THEN
   IF a.state IS DISTINCT FROM 'PENDING' OR a.revision IS DISTINCT FROM p_revision
     OR a.requester_team=p_team OR a.requester_account=actor
     OR public.swl_can_manage_roster(a.requester_team) IS TRUE
   THEN RAISE EXCEPTION 'PF_CANCEL_RESPONSE_DENIED' USING ERRCODE='42501'; END IF;
   UPDATE swl_private.pf_challenge_cancel SET state=CASE WHEN p_action='accept' THEN 'ACCEPTED' ELSE 'REJECTED' END,
     decided_by=actor,decided_at=now() WHERE challenge_id=c.id RETURNING * INTO a;
   IF p_action='accept' THEN
     UPDATE public.swl_v56_challenges SET status='CANCELLED' WHERE id=c.id;
   END IF;
 ELSE RAISE EXCEPTION 'PF_CANCEL_ACTION' USING ERRCODE='22023';
 END IF;
 INSERT INTO swl_private.pf_challenge_cancel_audit(challenge_id,revision,action,account,team)
 VALUES(c.id,a.revision,p_action,actor,p_team);
 RETURN jsonb_build_object('state',a.state,'revision',a.revision,'requester_team',a.requester_team,
   'available',a.state<>'ACCEPTED');
END
$rpc$;
REVOKE ALL ON FUNCTION public.swl_pf_challenge_cancel(uuid,uuid,text,bigint) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf_challenge_cancel(uuid,uuid,text,bigint) TO authenticated;
SET LOCAL lock_timeout='5s';
DO $$ BEGIN
 IF to_regprocedure('swl_private.v59_notice_emit(text,text,text,text,uuid,uuid,uuid,uuid,boolean,uuid)') IS NULL
 THEN RAISE EXCEPTION 'PF20_NOTICE_CONTRACT_MISSING'; END IF;
END $$;
CREATE FUNCTION swl_private.pf_challenge_cancel_notice() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE c public.swl_v56_challenges%ROWTYPE; target uuid;
BEGIN
 SELECT * INTO STRICT c FROM public.swl_v56_challenges WHERE id=NEW.challenge_id;
 -- Retain the inbox history but revoke eligibility of resolved requests.
 IF NEW.action IN ('accept','reject') THEN
   UPDATE swl_private.v59_notice_inbox SET invalidated_at=now()
     WHERE challenge_id=c.id AND kind='CANCEL_REQUEST'
       AND event_key=c.id||':pf20:'||NEW.revision||':request'
       AND invalidated_at IS NULL;
 END IF;
 -- The existing challenge status trigger emits the final CANCELLED event.
 IF NEW.action='accept' THEN RETURN NEW; END IF;
 target:=CASE WHEN NEW.team=c.home_team_id THEN c.away_team_id ELSE c.home_team_id END;
 PERFORM swl_private.v59_notice_emit(
   c.id||':pf20:'||NEW.revision||':'||NEW.action,'CANCEL_REQUEST',
   CASE WHEN NEW.action='request' THEN 'Solicitud de cancelación' ELSE 'Cancelación rechazada' END,
   CASE WHEN NEW.action='request' THEN 'Consulta Agenda para responder.' ELSE 'El encuentro sigue confirmado.' END,
   c.home_team_id,c.away_team_id,NULL,c.id,true,target);
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION swl_private.pf_challenge_cancel_notice() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER pf_challenge_cancel_notice AFTER INSERT ON swl_private.pf_challenge_cancel_audit
 FOR EACH ROW EXECUTE FUNCTION swl_private.pf_challenge_cancel_notice();
COMMIT;
