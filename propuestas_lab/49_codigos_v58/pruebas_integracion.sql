-- Ejecutar en PostgreSQL aislado después de la migración.
BEGIN;
DO $$
DECLARE
  issuer uuid := gen_random_uuid();
  recipient uuid := gen_random_uuid();
  outsider uuid := gen_random_uuid();
  main_team uuid := gen_random_uuid();
  other_team uuid := gen_random_uuid();
  player uuid := gen_random_uuid();
  first_token text;
  token text;
BEGIN
  INSERT INTO auth.users(id,email,email_confirmed_at) VALUES
    (issuer,'issuer@example.invalid',now()),
    (recipient,'recipient@example.invalid',now()),
    (outsider,'outsider@example.invalid',NULL);
  INSERT INTO public.teams(id,name,province,team_code,created_by) VALUES
    (main_team,'Equipo de prueba','Santo Domingo','SWL-99881',issuer),
    (other_team,'Equipo de refuerzo','Santo Domingo','SWL-99882',outsider);
  INSERT INTO public.team_admins(team_id,user_id) VALUES
    (main_team,issuer),(main_team,recipient),(other_team,outsider);
  INSERT INTO public.players(id,universal_id,first_name,last_name)
    VALUES(player,'SWL-99881','Identidad','Existente');
  INSERT INTO public.rosters(team_id,player_id,is_refuerzo)
    VALUES(main_team,player,false),(other_team,player,true);
  IF has_function_privilege('anon','public.swl_v58_player_invitation(uuid,uuid,text,text)','EXECUTE')
    OR has_table_privilege('authenticated','swl_private.player_link_audit','SELECT') THEN
    RAISE EXCEPTION 'Permisos incorrectos';
  END IF;
  PERFORM set_config('request.jwt.claim.sub',outsider::text,true);
  BEGIN
    PERFORM public.swl_v58_player_invitation(other_team,player,'issue','recipient@example.invalid');
    RAISE EXCEPTION 'Emisión indebida como refuerzo';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  PERFORM set_config('request.jwt.claim.sub',recipient::text,true);
  BEGIN
    PERFORM public.swl_v58_player_invitation(main_team,player,'issue','recipient@example.invalid');
    RAISE EXCEPTION 'Autoemisión indebida';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  PERFORM set_config('request.jwt.claim.sub',issuer::text,true);
  BEGIN
    PERFORM public.swl_v58_player_invitation(main_team,player,'issue','outsider@example.invalid');
    RAISE EXCEPTION 'Se aceptó un correo sin confirmar';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'El destinatario debe tener una cuenta con correo verificado.' THEN RAISE; END IF;
  END;
  first_token := public.swl_v58_player_invitation(main_team,player,'issue','RECIPIENT@example.invalid')->>'token';
  IF public.swl_v58_player_invitation(main_team,player)->>'state' <> 'pending' OR length(first_token) <> 64 THEN
    RAISE EXCEPTION 'Emisión incorrecta';
  END IF;
  PERFORM public.swl_v58_player_invitation(main_team,player,'revoke');
  IF public.swl_v58_player_invitation(main_team,player)->>'state' <> 'unlinked' THEN
    RAISE EXCEPTION 'Revocación incorrecta';
  END IF;
  token := public.swl_v58_player_invitation(main_team,player,'issue','recipient@example.invalid')->>'token';
  PERFORM set_config('request.jwt.claim.sub',outsider::text,true);
  BEGIN
    PERFORM public.swl_v58_claim_player_code('SWL-99881');
    RAISE EXCEPTION 'Canje indebido por tercero';
  EXCEPTION WHEN insufficient_privilege THEN
    IF SQLERRM <> 'No hay autorización vigente para ese código.' THEN RAISE; END IF;
  END;
  PERFORM set_config('request.jwt.claim.sub',recipient::text,true);
  BEGIN
    PERFORM public.swl_v58_claim_player_code('SWL-99883');
    RAISE EXCEPTION 'Canje con código distinto al autorizado';
  EXCEPTION WHEN insufficient_privilege THEN
    IF SQLERRM <> 'No hay autorización vigente para ese código.' THEN RAISE; END IF;
  END;
  UPDATE auth.users SET email='changed@example.invalid' WHERE id=recipient;
  BEGIN
    PERFORM public.swl_v58_claim_player_code('SWL-99881');
    RAISE EXCEPTION 'Canje con correo cambiado';
  EXCEPTION WHEN insufficient_privilege THEN
    IF SQLERRM <> 'No hay autorización vigente para ese código.' THEN RAISE; END IF;
  END;
  UPDATE auth.users SET email='recipient@example.invalid' WHERE id=recipient;
  PERFORM public.swl_v58_claim_player_code('SWL-99881');
  BEGIN
    PERFORM public.swl_v58_claim_player_code('SWL-99881');
    RAISE EXCEPTION 'Canje duplicado';
  EXCEPTION WHEN insufficient_privilege THEN
    IF SQLERRM <> 'No hay autorización vigente para ese código.' THEN RAISE; END IF;
  END;
  IF (SELECT count(*) FROM swl_private.player_link_audit WHERE player_id=player)<>4
    OR NOT EXISTS (SELECT 1 FROM swl_private.player_identity WHERE player_id=player AND account_id=recipient)
    OR (SELECT count(*) FROM public.players WHERE universal_id='SWL-99881')<>1 THEN
    RAISE EXCEPTION 'Auditoría o identidad incorrecta';
  END IF;
  PERFORM set_config('request.jwt.claim.sub',issuer::text,true);
  IF public.swl_v58_player_invitation(main_team,player)->>'state' <> 'linked' THEN
    RAISE EXCEPTION 'Estado vinculado incorrecto';
  END IF;
  IF public.swl_v58_register_my_player(main_team,'Mi','Ficha','11','P',NULL,NULL)->>'universal_id'
    !~ '^SWL-[0-9]{4,}$' THEN RAISE EXCEPTION 'Registro propio inválido'; END IF;
  BEGIN
    PERFORM public.swl_v58_register_my_player(main_team,'Mi','Ficha','11','P',NULL,NULL);
    RAISE EXCEPTION 'Registro propio duplicado';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'Tu cuenta ya tiene una ficha vinculada o una autorización pendiente.' THEN RAISE; END IF;
  END;
END $$;
ROLLBACK;
