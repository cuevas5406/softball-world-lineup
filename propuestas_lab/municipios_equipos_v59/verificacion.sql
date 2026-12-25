BEGIN;
DO $acl$
BEGIN
  IF has_function_privilege('anon','public.swl_v59_create_team_with_municipality(text,text,text)','EXECUTE')
    OR has_function_privilege('anon','public.swl_v59_team_municipalities(text)','EXECUTE')
    OR has_table_privilege('authenticated','swl_private.v59_team_municipalities','SELECT')
  THEN RAISE EXCEPTION 'MUNICIPAL_ACL'; END IF;
END $acl$;
SET LOCAL ROLE authenticated;
DO $no_session$
BEGIN
  IF EXISTS(SELECT FROM public.swl_v59_team_municipalities('Santo Domingo')) THEN RAISE EXCEPTION 'MUNICIPAL_NO_SESSION'; END IF;
END $no_session$;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',true);
DO $invalid$
BEGIN
  BEGIN
    PERFORM public.swl_v59_create_team_with_municipality('No confirmado','Santo Domingo','Santo Domingo Oeste');
    RAISE EXCEPTION 'MUNICIPAL_UNCONFIRMED_ACCEPTED';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'Se requiere una cuenta con correo confirmado' THEN RAISE; END IF;
  END;
END $invalid$;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',true);
DO $valid$
BEGIN
  IF (SELECT array_agg(municipality) FROM public.swl_v59_team_municipalities('Distrito Nacional'))
      IS DISTINCT FROM ARRAY['Santo Domingo de Guzmán']
    OR NOT EXISTS(SELECT FROM public.swl_v59_team_municipalities('Santo Domingo') WHERE municipality='Santo Domingo Oeste')
    OR EXISTS(SELECT FROM public.swl_v59_team_municipalities('Santiago') WHERE municipality='Santo Domingo Oeste')
  THEN RAISE EXCEPTION 'MUNICIPAL_FILTER'; END IF;
  BEGIN
    PERFORM public.swl_v59_create_team_with_municipality('Pareja inválida','Santiago','Santo Domingo Oeste');
    RAISE EXCEPTION 'MUNICIPAL_MISMATCH_ACCEPTED';
  EXCEPTION WHEN invalid_parameter_value THEN NULL;
  END;
  PERFORM public.swl_v59_create_team_with_municipality('Equipo nuevo','Santo Domingo','Santo Domingo Oeste');
  PERFORM public.swl_create_team('Cliente anterior','Santiago');
END $valid$;
RESET ROLE;
DO $rows$
BEGIN
  IF (SELECT count(*) FROM public.teams) <> 3 OR NOT EXISTS (
    SELECT FROM public.teams t
    JOIN public.team_admins a ON a.team_id=t.id AND a.user_id=t.created_by AND a.status='active'
    JOIN public.team_admin_audit h ON h.team_id=t.id AND h.actor_id=t.created_by AND h.action='TEAM_CREATED'
    WHERE t.name='Equipo nuevo' AND t.province='Santo Domingo' AND t.municipality='Santo Domingo Oeste'
  ) OR (SELECT count(*) FROM public.teams WHERE municipality IS NULL)<>2
  THEN RAISE EXCEPTION 'MUNICIPAL_ATOMIC_CREATE'; END IF;
END $rows$;
ROLLBACK;
SELECT 'MUNICIPAL_FILTER_CREATE_ACL_OK';
