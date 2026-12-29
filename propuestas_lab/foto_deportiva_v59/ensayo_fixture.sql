\set ON_ERROR_STOP on
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN BYPASSRLS;
CREATE SCHEMA auth;
CREATE SCHEMA storage;
CREATE SCHEMA swl_private;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$
 SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid
$$;
GRANT USAGE ON SCHEMA auth,storage,public TO anon,authenticated;
GRANT EXECUTE ON FUNCTION auth.uid() TO anon,authenticated;
CREATE TABLE public.players(id uuid PRIMARY KEY);
CREATE TABLE swl_private.player_identity(player_id uuid PRIMARY KEY REFERENCES public.players(id),account_id uuid UNIQUE NOT NULL,photo_path text);
CREATE TABLE swl_private.v59_fan_adult_authorization(player_id uuid PRIMARY KEY REFERENCES public.players(id),authorized_at timestamptz NOT NULL DEFAULT now(),revoked_at timestamptz,evidence_ref text NOT NULL,approved_photo_url text);
CREATE TABLE swl_private.v59_public_player(player_id uuid PRIMARY KEY REFERENCES public.players(id),listed boolean NOT NULL);
CREATE TABLE storage.buckets(id text PRIMARY KEY,public boolean NOT NULL);
CREATE TABLE storage.objects(bucket_id text REFERENCES storage.buckets(id),name text NOT NULL,metadata jsonb,owner_id text,PRIMARY KEY(bucket_id,name));
ALTER TABLE storage.objects ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON storage.objects TO anon,authenticated;
-- Legacy normal private access, plus deliberately overbroad grants on the new namespace.
-- The new restrictive guard must defeat these on every operation.
CREATE POLICY legacy_private ON storage.objects FOR ALL TO authenticated
 USING (owner_id=auth.uid()::text AND name NOT LIKE 'sports/%')
 WITH CHECK (owner_id=auth.uid()::text AND name NOT LIKE 'sports/%');
CREATE POLICY legacy_overbroad_sports ON storage.objects FOR ALL TO anon,authenticated
 USING (name LIKE 'sports/%') WITH CHECK (name LIKE 'sports/%');
INSERT INTO storage.buckets VALUES ('swl-player-photos',false),('unrelated',false);
INSERT INTO public.players VALUES ('11111111-1111-4111-8111-111111111111'),('22222222-2222-4222-8222-222222222222'),('33333333-3333-4333-8333-333333333333');
INSERT INTO swl_private.player_identity VALUES
 ('11111111-1111-4111-8111-111111111111','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','private/a.jpg'),
 ('22222222-2222-4222-8222-222222222222','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','private/b.jpg'),
 ('33333333-3333-4333-8333-333333333333','cccccccc-cccc-4ccc-8ccc-cccccccccccc',NULL);
INSERT INTO swl_private.v59_fan_adult_authorization(player_id,evidence_ref) VALUES ('11111111-1111-4111-8111-111111111111','synthetic only'),('22222222-2222-4222-8222-222222222222','synthetic only');
INSERT INTO storage.objects VALUES
 ('swl-player-photos','private/a.jpg','{"mimetype":"image/jpeg","size":100}','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'),
 ('swl-player-photos','private/b.jpg','{"mimetype":"image/jpeg","size":100}','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'),
 ('unrelated','sports/other.jpg','{}',NULL);
CREATE FUNCTION public.test_assert(ok boolean,label text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN IF ok IS DISTINCT FROM true THEN RAISE EXCEPTION 'ASSERT FAIL: %',label; END IF; RAISE NOTICE 'PASS: %',label; END $$;
CREATE FUNCTION public.test_deny(statement text,wanted text,label text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
 BEGIN EXECUTE statement; EXCEPTION WHEN OTHERS THEN
  IF SQLSTATE=wanted THEN RAISE NOTICE 'PASS: %',label; RETURN; END IF;
  RAISE;
 END;
 RAISE EXCEPTION 'ASSERT FAIL (unexpected success): %',label;
END $$;
