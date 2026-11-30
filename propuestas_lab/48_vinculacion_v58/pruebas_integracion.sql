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
  founder_player uuid := gen_random_uuid();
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
    PERFORM public.swl_v57_claim_player(token);
    RAISE EXCEPTION 'Canje indebido por tercero';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'Invitación inválida o vencida.' THEN RAISE; END IF;
  END;
  PERFORM set_config('request.jwt.claim.sub',recipient::text,true);
  BEGIN
    PERFORM public.swl_v57_claim_player(first_token);
    RAISE EXCEPTION 'Canje de un token revocado';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'Invitación inválida o vencida.' THEN RAISE; END IF;
  END;
  UPDATE auth.users SET email='changed@example.invalid' WHERE id=recipient;
  BEGIN
    PERFORM public.swl_v57_claim_player(token);
    RAISE EXCEPTION 'Canje con correo cambiado';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'El correo verificado de la invitación cambió.' THEN RAISE; END IF;
  END;
  UPDATE auth.users SET email='recipient@example.invalid' WHERE id=recipient;
  PERFORM public.swl_v57_claim_player(token);
  BEGIN
    PERFORM public.swl_v57_claim_player(token);
    RAISE EXCEPTION 'Canje duplicado';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'Invitación inválida o vencida.' THEN RAISE; END IF;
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
  INSERT INTO public.players(id,universal_id,first_name,last_name)
    VALUES(founder_player,'SWL-99882','Fundador','Verificado');
  INSERT INTO public.rosters(team_id,player_id,is_refuerzo) VALUES (main_team,founder_player,false);
  token := replace(gen_random_uuid()::text,'-','') || replace(gen_random_uuid()::text,'-','');
  -- Simula al operador privilegiado después de la verificación independiente.
  INSERT INTO swl_private.player_invitation(account_id,player_id,token_hash,expires_at)
  VALUES(issuer,founder_player,sha256(convert_to(token,'UTF8')),now()+interval '15 minutes');
  PERFORM public.swl_v57_claim_player(token);
  IF NOT EXISTS (SELECT FROM swl_private.player_identity WHERE account_id=issuer AND player_id=founder_player)
    OR NOT EXISTS (SELECT FROM swl_private.player_link_audit WHERE account_id=issuer AND player_id=founder_player AND action='claimed')
    OR NOT EXISTS (SELECT FROM public.team_admins WHERE user_id=issuer AND team_id=main_team AND status='active')
    OR EXISTS (SELECT FROM swl_private.player_invitation WHERE account_id=issuer) THEN
    RAISE EXCEPTION 'Falló el canje excepcional del fundador';
  END IF;
END $$;
ROLLBACK;
