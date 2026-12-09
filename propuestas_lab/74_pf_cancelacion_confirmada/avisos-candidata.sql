-- Candidata complementaria 74: no instalar sin autorización.
BEGIN;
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
