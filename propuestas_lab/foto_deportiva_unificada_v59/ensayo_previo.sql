\set ON_ERROR_STOP on
ALTER TABLE swl_private.player_identity ADD COLUMN bio text;
UPDATE swl_private.player_identity SET photo_path='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/0.jpg',bio='Sintético' WHERE account_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
INSERT INTO storage.objects(bucket_id,name,metadata,owner_id)
SELECT 'swl-player-photos','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/'||n||'.jpg','{"mimetype":"image/jpeg","size":100}'::jsonb,'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' FROM generate_series(0,6) n;
INSERT INTO storage.objects(bucket_id,name,metadata,owner_id)
SELECT 'swl-player-photos','sports/11111111-1111-4111-8111-111111111111/00000000-0000-4000-8000-00000000001'||n||'.jpg','{"mimetype":"image/jpeg","size":100}'::jsonb,'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' FROM generate_series(0,5) n;
INSERT INTO storage.objects VALUES ('swl-player-photos','cccccccc-cccc-4ccc-8ccc-cccccccccccc/1.jpg','{"mimetype":"image/jpeg","size":100}','cccccccc-cccc-4ccc-8ccc-cccccccccccc');
INSERT INTO storage.objects VALUES ('swl-player-photos','cccccccc-cccc-4ccc-8ccc-cccccccccccc/2.jpg','{"mimetype":"image/jpeg","size":100}','cccccccc-cccc-4ccc-8ccc-cccccccccccc');
INSERT INTO storage.objects VALUES ('swl-player-photos','sports/33333333-3333-4333-8333-333333333333/00000000-0000-4000-8000-000000000001.jpg','{"mimetype":"image/jpeg","size":100}','cccccccc-cccc-4ccc-8ccc-cccccccccccc');
