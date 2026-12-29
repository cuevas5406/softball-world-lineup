\set ON_ERROR_STOP on
\set a 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
\set b 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
\set c 'cccccccc-cccc-4ccc-8ccc-cccccccccccc'
\set player '11111111-1111-4111-8111-111111111111'
\set p0 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/0.jpg'
\set p1 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/1.jpg'
\set p2 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/2.jpg'
\set p3 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/3.jpg'
\set p4 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/4.jpg'
\set cp 'cccccccc-cccc-4ccc-8ccc-cccccccccccc/1.jpg'
\set cp2 'cccccccc-cccc-4ccc-8ccc-cccccccccccc/2.jpg'
\set cs1 'sports/33333333-3333-4333-8333-333333333333/00000000-0000-4000-8000-000000000001.jpg'
\set s0 'sports/11111111-1111-4111-8111-111111111111/00000000-0000-4000-8000-000000000010.jpg'
\set s1 'sports/11111111-1111-4111-8111-111111111111/00000000-0000-4000-8000-000000000011.jpg'
\set s2 'sports/11111111-1111-4111-8111-111111111111/00000000-0000-4000-8000-000000000012.jpg'
\set s3 'sports/11111111-1111-4111-8111-111111111111/00000000-0000-4000-8000-000000000013.jpg'
\set missing 'sports/11111111-1111-4111-8111-111111111111/00000000-0000-4000-8000-000000000099.jpg'
SELECT public.test_assert(NOT has_function_privilege('anon','public.swl_v59_set_my_unified_photo(text,text,text,text)','EXECUTE'),'anon denied unified');
SELECT public.test_assert(NOT has_function_privilege('service_role','public.swl_v59_set_my_unified_photo(text,text,text,text)','EXECUTE'),'service role denied unified');
SELECT public.test_assert(NOT has_function_privilege('authenticated','public.swl_v59_set_my_sports_photo(text,text)','EXECUTE'),'independent publishing denied');
SELECT public.test_assert((SELECT photo_path FROM swl_private.player_identity WHERE account_id=:'a')=:'p0' AND (SELECT object_path FROM swl_private.v59_sports_photo WHERE player_id=:'player')=:'s0','installation preserves previously selected photos');

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',:'a',false);
SELECT public.test_assert((public.swl_v59_set_my_unified_photo(:'p0',:'p1',:'s0',:'s1')->>'object_path')=:'s1','paired change committed');
SELECT public.test_deny(format('SELECT public.swl_v59_set_my_unified_photo(%L,%L,%L,%L)',:'p0',:'p2',:'s0',:'s2'),'40001','stale pair denied');
SELECT public.test_deny(format('SELECT public.swl_v59_set_my_unified_photo(%L,%L,%L,%L)',:'p1',:'p2',:'s1',:'s1'),'22023','stale public copy denied');
SELECT public.test_deny(format('SELECT public.swl_v59_set_my_unified_photo(%L,%L,%L,%L)',:'p1',:'p1',:'s1',:'s2'),'22023','sports-only replacement denied');
SELECT public.test_deny(format('SELECT public.swl_v59_set_my_unified_photo(%L,%L,%L,%L)',:'p1',:'p2',:'s1',:'missing'),'42501','missing public object rolls back whole pair');
SELECT public.test_deny(format('SELECT public.swl_v59_set_my_unified_photo(%L,%L,%L,%L)',:'p1',:'cp',:'s1',:'s2'),'P0001','foreign private object denied');
SELECT public.test_deny(format('SELECT public.swl_v59_set_my_sports_photo(%L,%L)',:'s1',:'s2'),'42501','legacy sports write denied');
RESET ROLE;
SELECT public.test_assert((SELECT photo_path FROM swl_private.player_identity WHERE account_id=:'a')=:'p1' AND (SELECT object_path FROM swl_private.v59_sports_photo WHERE player_id=:'player')=:'s1','failed mutations leave both paths unchanged');
SELECT public.test_assert((SELECT count(*) FROM swl_private.pf92_retired_player_photo WHERE account_id=:'a')=1 AND EXISTS(SELECT 1 FROM swl_private.pf92_retired_player_photo WHERE path=:'p0'),'rollback also preserves retirement journal');
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',:'b',false);
SELECT public.test_assert((SELECT count(*) FROM public.swl_v59_sports_photo_paths(ARRAY[:'player'::uuid]))=1 AND (SELECT count(*) FROM storage.objects WHERE name=:'p1')=0,'public projection visible; private path restricted');
RESET ROLE;
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',:'a',false);
SELECT public.test_assert((public.swl_v59_set_my_unified_photo(:'p1',:'p1',:'s1',NULL)->>'object_path') IS NULL,'withdraw public only');
RESET ROLE;
SELECT public.test_assert((SELECT photo_path FROM swl_private.player_identity WHERE account_id=:'a')=:'p1' AND NOT EXISTS(SELECT 1 FROM swl_private.v59_sports_photo WHERE player_id=:'player'),'withdrawal preserves profile');
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',:'a',false);
SELECT public.swl_v59_set_my_unified_photo(:'p1',:'p2',NULL,:'s2');
SELECT public.swl_pf_replace_my_player_photo(:'p2',:'p3');
RESET ROLE;
SELECT public.test_assert((SELECT photo_path FROM swl_private.player_identity WHERE account_id=:'a')=:'p3' AND NOT EXISTS(SELECT 1 FROM swl_private.v59_sports_photo WHERE player_id=:'player'),'older private client cannot retain stale public photo');
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',:'c',false);
SELECT public.test_assert((public.swl_v59_set_my_unified_photo(NULL,:'cp',NULL,NULL)->>'profile_path')=:'cp','ineligible owner can still keep private image');
SELECT public.test_deny(format('SELECT public.swl_v59_set_my_unified_photo(%L,%L,%L,%L)',:'cp',:'p4',NULL,:'s3'),'P0001','foreign paths never accepted');
SELECT public.test_deny(format('SELECT public.swl_v59_set_my_unified_photo(%L,%L,%L,%L)',:'cp',:'cp2',NULL,:'cs1'),'42501','ineligible owner cannot publish own photo');
RESET ROLE;
SELECT public.test_assert((SELECT photo_path FROM swl_private.player_identity WHERE account_id=:'c')=:'cp','failed ineligible publication rolls back private update');
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',:'a',false);
SELECT public.swl_v59_set_my_unified_photo(:'p3',:'p4',NULL,:'s3');
RESET ROLE;
SELECT public.test_assert((SELECT count(*) FROM public.players)=3 AND (SELECT count(*) FROM swl_private.player_identity)=3,'identities preserved');

