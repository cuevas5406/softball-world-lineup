BEGIN;
SET LOCAL lock_timeout='5s';
CREATE TABLE IF NOT EXISTS swl_private.pf93_editorial (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 kind text NOT NULL CHECK(kind IN ('campaign','carousel')),
 campaign_id uuid UNIQUE,
 revision integer NOT NULL DEFAULT 1,
 base_revision integer,
 draft jsonb,
 live jsonb,
 CHECK(kind='campaign' OR campaign_id IS NULL)
);
ALTER TABLE swl_private.pf93_editorial ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf93_editorial FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.swl_pf_editorial(p_action text,p_kind text,p_id uuid DEFAULT NULL,
 p_revision int DEFAULT NULL,p_payload jsonb DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $editorial$
DECLARE item swl_private.pf93_editorial%ROWTYPE; payload jsonb; result jsonb;
BEGIN
 PERFORM swl_private.pf_backoffice_require('sponsors');
 IF p_kind IS NULL OR p_kind NOT IN ('campaign','carousel') THEN RAISE EXCEPTION 'PF93_KIND'; END IF;
 IF p_action='list' THEN
   RETURN (SELECT coalesce(jsonb_agg(to_jsonb(e) ORDER BY id),'[]') FROM swl_private.pf93_editorial e WHERE kind=p_kind);
 END IF;
 IF p_id IS NOT NULL THEN
   SELECT * INTO STRICT item FROM swl_private.pf93_editorial WHERE id=p_id AND kind=p_kind FOR UPDATE;
   IF item.revision IS DISTINCT FROM p_revision THEN RAISE EXCEPTION 'PF93_CHANGED'; END IF;
 END IF;
 IF p_action='draft' THEN
   payload:=p_payload->'content';
   IF jsonb_typeof(payload) IS DISTINCT FROM 'object' OR octet_length(payload::text)>16000
   THEN RAISE EXCEPTION 'PF93_INVALID_DRAFT'; END IF;
   IF p_id IS NULL THEN
     INSERT INTO swl_private.pf93_editorial(kind,campaign_id,base_revision,draft)
     VALUES(p_kind,(p_payload->>'campaign_id')::uuid,(p_payload->>'base_revision')::int,payload)
     RETURNING * INTO item;
   ELSE
     UPDATE swl_private.pf93_editorial SET draft=payload,revision=revision+1 WHERE id=p_id RETURNING * INTO item;
   END IF;
 ELSIF p_action='publish' AND p_id IS NOT NULL AND item.draft IS NOT NULL THEN
   payload:=item.draft;
   IF p_kind='campaign' THEN
     result:=public.swl_pf_backoffice_sponsors(item.campaign_id,item.base_revision,payload);
     item.campaign_id:=(result->>'id')::uuid;
     item.base_revision:=(result->>'revision')::int;
   ELSE
     IF coalesce(length(trim(payload->>'name')),0) NOT BETWEEN 1 AND 120
       OR coalesce(payload->>'category','') NOT IN ('Promoción','Novedad','Torneo','Comunicado')
       OR coalesce(payload->>'image_url','') !~ '^https://[a-zA-Z0-9.-]+/'
       OR coalesce(payload->>'destination','') !~ '^https://[a-zA-Z0-9.-]+([/:?#]|$)'
       OR jsonb_typeof(payload->'enabled') IS DISTINCT FROM 'boolean'
       OR coalesce(payload->>'position','') !~ '^[0-9]{1,4}$'
       OR (payload->>'starts_at') IS NULL OR (payload->>'ends_at') IS NULL
       OR (payload->>'starts_at')::timestamptz >= (payload->>'ends_at')::timestamptz
     THEN RAISE EXCEPTION 'PF93_INVALID_PUBLICATION'; END IF;
   END IF;
   UPDATE swl_private.pf93_editorial SET live=payload,draft=NULL,revision=revision+1,
     campaign_id=item.campaign_id,base_revision=item.base_revision WHERE id=p_id RETURNING * INTO item;
   INSERT INTO swl_private.pf_backoffice_audit(account_id,action,target_id)
     VALUES(auth.uid(),'editorial_publish',item.id);
 ELSE RAISE EXCEPTION 'PF93_INVALID_ACTION'; END IF;
 RETURN to_jsonb(item);
END
$editorial$;
REVOKE ALL ON FUNCTION public.swl_pf_editorial(text,text,uuid,int,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf_editorial(text,text,uuid,int,jsonb) TO authenticated;

CREATE FUNCTION public.swl_pf_carousel()
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $carousel$
 SELECT coalesce(jsonb_agg(jsonb_build_object(
   'name',live->>'name','image',live->>'image_url','destination',live->>'destination',
   'enabled',true,'starts',live->>'starts_at','ends',live->>'ends_at',
   'category',live->>'category') ORDER BY (live->>'position')::integer,id),'[]')
 FROM swl_private.pf93_editorial
 WHERE kind='carousel' AND live->'enabled'='true'::jsonb
   AND (live->>'starts_at')::timestamptz<=now() AND (live->>'ends_at')::timestamptz>now();
$carousel$;
REVOKE ALL ON FUNCTION public.swl_pf_carousel() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf_carousel() TO authenticated,anon;
COMMIT;
