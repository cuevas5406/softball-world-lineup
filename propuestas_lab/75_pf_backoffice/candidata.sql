-- Candidata PF-19. No instalar sin autorización; depende de 72.
BEGIN;
SET LOCAL lock_timeout='5s';
CREATE TABLE swl_private.pf_backoffice_audit(
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 account_id uuid NOT NULL, action text NOT NULL,
 target_id uuid, recorded_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE swl_private.pf_backoffice_audit ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf_backoffice_audit FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION swl_private.pf_backoffice_require(p_scope text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF auth.uid() IS NULL OR coalesce(auth.jwt()->>'aal','') <> 'aal2'
 OR NOT EXISTS(SELECT FROM auth.sessions s WHERE s.user_id=auth.uid()
     AND s.id::text=auth.jwt()->>'session_id'
     AND (s.not_after IS NULL OR s.not_after>now()))
 OR NOT (CASE p_scope
   WHEN 'sponsors' THEN EXISTS(SELECT FROM swl_private.v59_ad_admin WHERE user_id=auth.uid())
   WHEN 'stadiums' THEN EXISTS(SELECT FROM swl_private.pf_stadium_reviewer WHERE account_id=auth.uid())
   ELSE false END)
 THEN RAISE EXCEPTION 'PF_BACKOFFICE_ACCESS' USING ERRCODE='42501'; END IF;
END $$;
REVOKE ALL ON FUNCTION swl_private.pf_backoffice_require(text) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.swl_pf_backoffice_capabilities()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE sponsors boolean := false; stadiums boolean := false;
BEGIN
 BEGIN PERFORM swl_private.pf_backoffice_require('sponsors'); sponsors:=true;
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN PERFORM swl_private.pf_backoffice_require('stadiums'); stadiums:=true;
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 RETURN jsonb_build_object('sponsors',sponsors,'stadiums',stadiums);
END $$;

CREATE FUNCTION public.swl_pf_backoffice_sponsors(p_id uuid DEFAULT NULL,p_revision integer DEFAULT NULL,p_data jsonb DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE result jsonb;
BEGIN
 PERFORM swl_private.pf_backoffice_require('sponsors');
 result:=public.swl_v59_manage_sponsor(p_id,p_revision,p_data);
 IF p_data IS NOT NULL THEN
 INSERT INTO swl_private.pf_backoffice_audit(account_id,action,target_id)
 VALUES(auth.uid(),CASE WHEN p_id IS NULL THEN 'sponsor_create' ELSE 'sponsor_update' END,(result->>'id')::uuid);
 END IF;
 RETURN result;
END $$;

CREATE FUNCTION public.swl_pf_backoffice_stadiums()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 PERFORM swl_private.pf_backoffice_require('stadiums');
 RETURN coalesce((SELECT jsonb_agg(to_jsonb(q)) FROM public.swl_pf_stadium_review_queue() q),'[]'::jsonb);
END $$;

CREATE FUNCTION public.swl_pf_backoffice_stadium_decision(p_stadium uuid,p_approved boolean)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 PERFORM swl_private.pf_backoffice_require('stadiums');
 PERFORM public.swl_pf_stadium_review_decision(p_stadium,p_approved);
 INSERT INTO swl_private.pf_backoffice_audit(account_id,action,target_id)
 VALUES(auth.uid(),CASE WHEN p_approved THEN 'stadium_approve' ELSE 'stadium_private' END,p_stadium);
END $$;

CREATE FUNCTION public.swl_pf_backoffice_stadium_picture(p_stadium uuid)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $picture$
BEGIN
 PERFORM swl_private.pf_backoffice_require('stadiums');
 RETURN (SELECT replace(encode(p.png,'base64'),chr(10),'') FROM swl_private.pf_stadium_picture p WHERE p.stadium_id=p_stadium);
END $picture$;

REVOKE ALL ON FUNCTION public.swl_pf_backoffice_stadium_picture(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf_backoffice_stadium_picture(uuid) TO authenticated;

REVOKE ALL ON FUNCTION public.swl_pf_backoffice_capabilities(),
 public.swl_pf_backoffice_sponsors(uuid,integer,jsonb),public.swl_pf_backoffice_stadiums(),
 public.swl_pf_backoffice_stadium_decision(uuid,boolean) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf_backoffice_capabilities(),
 public.swl_pf_backoffice_sponsors(uuid,integer,jsonb),public.swl_pf_backoffice_stadiums(),
 public.swl_pf_backoffice_stadium_decision(uuid,boolean) TO authenticated;
-- Guardar los permisos efectivos de las rutas heredadas antes del corte.
CREATE TABLE swl_private.pf_backoffice_legacy_acl (
 signature text NOT NULL, role_name text NOT NULL, grantable boolean NOT NULL,
 PRIMARY KEY(signature,role_name)
);
ALTER TABLE swl_private.pf_backoffice_legacy_acl ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf_backoffice_legacy_acl FROM PUBLIC,anon,authenticated,service_role;
INSERT INTO swl_private.pf_backoffice_legacy_acl
SELECT f.signature, CASE WHEN a.grantee=0 THEN 'PUBLIC' ELSE pg_get_userbyid(a.grantee) END,
 bool_or(a.is_grantable)
FROM (VALUES ('public.swl_v59_manage_sponsor(uuid,integer,jsonb)'),
 ('public.swl_pf_stadium_review_queue()'),
 ('public.swl_pf_stadium_review_decision(uuid,boolean)')) f(signature)
JOIN pg_proc p ON p.oid=to_regprocedure(f.signature)
CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a
WHERE a.privilege_type='EXECUTE' AND (a.grantee=0 OR pg_get_userbyid(a.grantee) IN ('anon','authenticated','service_role'))
GROUP BY 1,2;
-- Corte administrativo: solo las envolturas auditadas son accesibles al cliente.
REVOKE EXECUTE ON FUNCTION public.swl_v59_manage_sponsor(uuid,integer,jsonb),
 public.swl_pf_stadium_review_queue(),
 public.swl_pf_stadium_review_decision(uuid,boolean)
 FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION public.swl_pf_stadium_picture(p_stadium uuid DEFAULT NULL,p_game uuid DEFAULT NULL)
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $picture$
 SELECT replace(encode(p.png,'base64'),chr(10),'') FROM swl_private.pf_stadium_picture p
 JOIN swl_private.pf_stadium s ON s.id=p.stadium_id
 WHERE auth.uid() IS NOT NULL AND (
   (p_game IS NULL AND p_stadium=s.id AND (s.approved))
   OR (p_stadium IS NULL AND p_game IS NOT NULL AND s.approved AND EXISTS(
       SELECT FROM swl_private.pf_challenge_stadium c
       JOIN public.swl_v56_challenges h ON h.id=c.challenge_id
       WHERE c.stadium_id=s.id AND h.game_id=p_game
         AND public.swl_pf_game_stadium(p_game) IS NOT NULL)))
 LIMIT 1
$picture$;
-- Pendiente: verificación de dependencias y permisos efectivos en LAB antes de autorizar.
COMMIT;
