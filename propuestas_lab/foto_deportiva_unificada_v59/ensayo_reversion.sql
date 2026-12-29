\set ON_ERROR_STOP on
SELECT public.test_assert(to_regprocedure('public.swl_v59_set_my_unified_photo(text,text,text,text)') IS NULL,'unified RPC removed');
SELECT public.test_assert(has_function_privilege('authenticated','public.swl_v59_set_my_sports_photo(text,text)','EXECUTE'),'legacy operator privilege restored');
SELECT public.test_assert(NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgname='swl_v59_unified_photo_invalidate'),'unified trigger removed');
SELECT public.test_assert((SELECT photo_path FROM swl_private.player_identity WHERE account_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/5.jpg' AND (SELECT object_path FROM swl_private.v59_sports_photo WHERE player_id='11111111-1111-4111-8111-111111111111')='sports/11111111-1111-4111-8111-111111111111/00000000-0000-4000-8000-000000000014.jpg','reversion preserves last references');
SELECT public.test_assert((SELECT bio FROM swl_private.player_identity WHERE account_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')='Sintético','profile biography preserved');
