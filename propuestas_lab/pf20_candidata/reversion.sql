-- PF-20: reversion candidata. NO AUTORIZADA PARA LAB.
-- Conserva decisiones, avisos históricos y estados de encuentros.
-- No restaura cancelaciones confirmadas ni reactiva recordatorios.
BEGIN;
SET LOCAL lock_timeout = '5s';
LOCK TABLE public.swl_v56_challenges IN SHARE ROW EXCLUSIVE MODE;
LOCK TABLE swl_private.pf20_cancel_request IN SHARE ROW EXCLUSIVE MODE;
UPDATE swl_private.pf20_cancel_request
  SET decision = 'INVALIDATED', decided_at = clock_timestamp()
  WHERE decision = 'PENDING';
UPDATE swl_private.v59_notice_inbox n
  SET invalidated_at = clock_timestamp()
  WHERE n.invalidated_at IS NULL AND EXISTS (
    SELECT 1 FROM swl_private.pf20_cancel_request q
    WHERE n.challenge_id = q.challenge_id
      AND n.event_key = q.id::text || ':pf20:request'
  );
DROP TRIGGER pf20_guard_challenge_cancel ON public.swl_v56_challenges;
DROP TRIGGER pf20_cancel_notice ON swl_private.pf20_cancel_request;
DROP FUNCTION public.swl_pf20_challenge_cancel(uuid,uuid,text,uuid);
DROP FUNCTION swl_private.pf20_guard_challenge_cancel();
DROP FUNCTION swl_private.pf20_cancel_notice();
-- La tabla privada y su indice se conservan para auditoria.
-- La reinstalacion requiere una migracion compatible con esta tabla existente.
COMMIT;
