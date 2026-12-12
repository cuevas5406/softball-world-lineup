BEGIN;
SET LOCAL lock_timeout='5s';
DROP FUNCTION public.swl_pf_replace_my_player_photo(text,text);
DROP POLICY swl_pf92_delete_player_photo ON storage.objects;
DROP FUNCTION swl_private.pf92_can_delete_player_photo(text);
-- Keep the retired-path guard and ledger. A deleted file must stay retired.
COMMIT;
