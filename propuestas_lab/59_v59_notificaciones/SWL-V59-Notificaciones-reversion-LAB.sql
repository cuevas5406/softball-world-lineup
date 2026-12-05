BEGIN;
DROP TRIGGER swl_v59_notice_invalidate_cancelled ON public.swl_live_games;
DROP FUNCTION swl_private.v59_notice_invalidate_cancelled();
DROP TRIGGER swl_v59_notice_participation ON public.swl_game_lineups;
DROP TRIGGER swl_v59_notice_start_guard ON public.swl_live_games;
DROP TRIGGER swl_v59_notice_game ON public.swl_live_games;
DROP TRIGGER swl_v59_notice_cancel ON public.swl_v57_cancel_decisions;
DROP TRIGGER swl_v59_notice_challenge ON public.swl_v56_challenges;
DROP FUNCTION public.swl_v59_notice_authorize(uuid,text,uuid),public.swl_v59_notice_claim(timestamptz),public.swl_v59_notice_ack(uuid,text,text,boolean),
 public.swl_v59_notice_tick(),public.swl_v59_advance(uuid,text,integer),public.swl_v59_notifications(text,jsonb);
DROP FUNCTION swl_private.v59_notice_participation(),swl_private.v59_notice_start_guard(),swl_private.v59_notice_challenge(),
 swl_private.v59_notice_game(),swl_private.v59_notice_cancel(),
 swl_private.v59_notice_emit(text,text,text,text,uuid,uuid,uuid,uuid,boolean,uuid);
DROP FUNCTION swl_private.v59_notice_deliverable(uuid,text),swl_private.v59_notice_selected(uuid,uuid);
-- Las tablas privadas conservan preferencias, historial y el registro de entrega.
COMMIT;
