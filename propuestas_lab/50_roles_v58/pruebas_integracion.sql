-- Ejecutar solamente con una copia desechable del esquema.
BEGIN;
DO $$
DECLARE owner_id uuid := gen_random_uuid(); successor uuid := gen_random_uuid();
  temp_id uuid := gen_random_uuid(); team uuid := gen_random_uuid(); other uuid := gen_random_uuid();
  request_id uuid; game_id uuid; player uuid := gen_random_uuid();
BEGIN
  INSERT INTO auth.users(id,email,email_confirmed_at) VALUES
    (owner_id,'roles-owner@example.invalid',now()),(successor,'roles-next@example.invalid',now()),
    (temp_id,'roles-temp@example.invalid',now());
  INSERT INTO public.teams(id,name,province,team_code,created_by) VALUES
    (team,'Roles de prueba','Santo Domingo','SWL-99851',owner_id),
    (other,'Otro equipo','Santo Domingo','SWL-99852',owner_id);
  INSERT INTO public.team_admins(team_id,user_id) VALUES (team,owner_id),(other,owner_id);
  INSERT INTO public.players(id,universal_id,first_name,last_name) VALUES(player,'SWL-99851','Jugador','Prueba');
  INSERT INTO swl_private.player_identity(account_id,player_id) VALUES(owner_id,player);
  INSERT INTO public.swl_live_games(game_pin,status,home_team_id,away_team_id,home_manager_id,created_by)
    VALUES('SWL-998551','SCHEDULED',team,other,owner_id,owner_id) RETURNING id INTO game_id;
  PERFORM set_config('request.jwt.claim.sub',owner_id::text,true);
  PERFORM public.swl_v58_change_team_role('temporary',team,'roles-temp@example.invalid',p_hours=>24);
  IF swl_private.v58_capacity(team)<>2 THEN RAISE EXCEPTION 'Cupo temporal no registrado'; END IF;
  BEGIN
    INSERT INTO public.team_admins(team_id,user_id) VALUES(team,successor);
    RAISE EXCEPTION 'Tercer mánager admitido';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'El equipo ya tiene dos mánagers activos.' THEN RAISE; END IF;
  END;
  PERFORM set_config('request.jwt.claim.sub',temp_id::text,true);
  IF NOT public.swl_can_manage_roster(team) OR NOT (public.swl_v58_team_roles(team)->'members' @> jsonb_build_array(jsonb_build_object('id',temp_id))) THEN
    RAISE EXCEPTION 'Acceso temporal ausente';
  END IF;
  BEGIN
    PERFORM public.swl_v58_change_team_role('transfer',team,'roles-temp@example.invalid');
    RAISE EXCEPTION 'Autopromoción indebida';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  PERFORM public.swl_v58_change_team_role('resign',team);
  IF public.swl_can_manage_roster(team) THEN RAISE EXCEPTION 'La renuncia conservó permisos'; END IF;
  PERFORM set_config('request.jwt.claim.sub',owner_id::text,true);
  BEGIN
    PERFORM public.swl_v58_change_team_role('resign',team);
    RAISE EXCEPTION 'Salida indebida del titular';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  PERFORM public.swl_v58_change_team_role('invite',team,'roles-next@example.invalid');
  SELECT id INTO STRICT request_id FROM public.team_admin_requests WHERE team_id=team AND request_type='invite';
  PERFORM set_config('request.jwt.claim.sub',successor::text,true);
  PERFORM public.swl_v58_change_team_role('accept',p_request=>request_id);
  PERFORM set_config('request.jwt.claim.sub',owner_id::text,true);
  PERFORM public.swl_v58_change_team_role('transfer',team,'roles-next@example.invalid');
  SELECT id INTO STRICT request_id FROM public.team_admin_requests WHERE team_id=team AND request_type='transfer';
  IF swl_private.v58_owner(team)<>owner_id THEN RAISE EXCEPTION 'Transferencia unilateral'; END IF;
  PERFORM set_config('request.jwt.claim.sub',temp_id::text,true);
  BEGIN
    PERFORM public.swl_v58_change_team_role('accept',p_request=>request_id);
    RAISE EXCEPTION 'Aceptación de tercero';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  PERFORM set_config('request.jwt.claim.sub',successor::text,true);
  PERFORM public.swl_v58_change_team_role('accept',p_request=>request_id);
  IF swl_private.v58_owner(team)<>successor THEN RAISE EXCEPTION 'Titular incorrecto'; END IF;
  PERFORM public.swl_v58_change_team_role('temporary',team,'roles-temp@example.invalid',p_hours=>24);
  PERFORM public.swl_v58_change_team_role('revoke',team,p_target=>temp_id);
  INSERT INTO public.team_managers(team_id,user_id,manager_type,starts_at,expires_at)
    VALUES(team,temp_id,'temporary',now()-interval '2 hours',now()-interval '1 hour');
  PERFORM set_config('request.jwt.claim.sub',temp_id::text,true);
  IF public.swl_can_manage_roster(team) OR swl_private.v58_capacity(team)<>1 THEN RAISE EXCEPTION 'Caducidad incorrecta'; END IF;
  PERFORM set_config('request.jwt.claim.sub',owner_id::text,true);
  IF public.swl_can_manage_roster(team) OR NOT public.swl_can_manage_roster(other)
    OR NOT EXISTS (SELECT FROM swl_private.player_identity WHERE account_id=owner_id AND player_id=player)
    OR NOT EXISTS (SELECT FROM public.team_admin_audit WHERE team_id=team AND action='ADMIN_TRANSFER_ACCEPTED') THEN
    RAISE EXCEPTION 'Identidad, auditoría u otros equipos no preservados';
  END IF;
  BEGIN
    UPDATE public.swl_live_games SET updated_at=clock_timestamp() WHERE id=game_id;
    RAISE EXCEPTION 'Asignación histórica conservó permiso de escritura';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  IF has_function_privilege('authenticated','public.swl_revoke_admin(uuid,uuid)','execute')
    OR has_function_privilege('anon','public.swl_v58_team_roles(uuid)','execute') THEN
    RAISE EXCEPTION 'Permisos incorrectos';
  END IF;
END $$;
ROLLBACK;
