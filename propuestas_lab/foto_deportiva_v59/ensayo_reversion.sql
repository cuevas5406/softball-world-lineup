\set ON_ERROR_STOP on
SELECT public.test_assert(to_regclass('swl_private.v59_sports_photo') IS NULL,'active table removed');
SELECT public.test_assert(to_regclass('swl_private.v59_sports_photo_archived') IS NOT NULL,'authorization history retained');
SELECT public.test_assert((SELECT count(*) FROM swl_private.v59_sports_photo_archived)=1,'one active authorization archived');
SELECT public.test_assert(NOT has_table_privilege('authenticated','swl_private.v59_sports_photo_archived','SELECT'),'archived authorization private');
SELECT public.test_assert(to_regprocedure('public.swl_v59_sports_photo_paths(uuid[])') IS NULL,'public photo RPC removed');
SELECT public.test_assert((SELECT count(*) FROM public.players)=3 AND (SELECT count(*) FROM swl_private.player_identity)=3,'identities preserved');
SELECT public.test_assert((SELECT count(*) FROM storage.objects WHERE name LIKE 'private/%')=2,'private objects unchanged');
SELECT public.test_assert((SELECT count(*) FROM storage.objects WHERE bucket_id='swl-player-photos' AND name LIKE 'sports/%')>=1,'sports files preserved but inaccessible');
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',false);
SELECT public.test_assert((SELECT count(*) FROM storage.objects WHERE bucket_id='swl-player-photos' AND name LIKE 'sports/%')=0,'retired sports paths denied authenticated despite legacy policy');
SELECT public.test_assert((SELECT count(*) FROM storage.objects WHERE name='private/b.jpg')=1,'legacy access maintained');
RESET ROLE;
SET ROLE anon;
SELECT set_config('request.jwt.claim.sub','',false);
SELECT public.test_assert((SELECT count(*) FROM storage.objects WHERE bucket_id='swl-player-photos' AND name LIKE 'sports/%')=0,'retired sports paths denied anon despite legacy policy');
RESET ROLE;
