-- Only removes RPC entrypoints. Original event, correction audit,
-- and PF106-B effective projections are untouched.
BEGIN;
SET LOCAL lock_timeout='5s';
DROP FUNCTION public.swl_v59_undo_fourth_out_appeal(uuid,bigint);
DROP FUNCTION public.swl_v59_apply_fourth_out_appeal(uuid,bigint,integer,integer,text,boolean,boolean);
COMMIT;
