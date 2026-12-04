DO $test$
DECLARE
  manager uuid := gen_random_uuid();
  other uuid := gen_random_uuid();
  player_account uuid := gen_random_uuid();
  unverified uuid := gen_random_uuid();
  team uuid := gen_random_uuid();
  player uuid;
  second_player uuid;
  token text;
  challenge text;
  sports_code text;
BEGIN
  INSERT INTO auth.users VALUES(manager,'manager@example.invalid',now()),
    (other,'other@example.invalid',now()),(player_account,'player@example.invalid',now()),
    (unverified,'pending@example.invalid',NULL);
  INSERT INTO public.teams VALUES(team,manager);
  INSERT INTO public.team_admins VALUES(team,manager,'active');
  PERFORM set_config('request.jwt.claim.sub',manager::text,true);
  player := (public.swl_v56_register_player_positions(team,'Nombre','Apellido','','SS','2B','')->>'player_id')::uuid;
  second_player := (public.swl_v56_register_player_positions(team,'Otro','Pelotero','','P','1B','')->>'player_id')::uuid;
  sports_code := (SELECT universal_id FROM public.players WHERE id=player);
  INSERT INTO public.rosters VALUES(team,player,false,NULL),(team,second_player,false,NULL);
  IF (SELECT secondary_position FROM public.swl_v59_player_positions(team) WHERE player_id=player) IS DISTINCT FROM '2B' OR
     (SELECT secondary_position FROM public.swl_v59_player_positions(team) WHERE player_id=second_player) IS DISTINCT FROM '1B' THEN
    RAISE EXCEPTION 'No se recuperaron las posiciones de registro';
  END IF;
  PERFORM public.swl_v56_edit_player_positions(team,player,'SS','3B');
  IF (SELECT secondary_position FROM public.swl_v59_player_positions(team) WHERE player_id=player) IS DISTINCT FROM '3B' THEN
    RAISE EXCEPTION 'La edición no se recuperó';
  END IF;
  PERFORM public.swl_v56_edit_player_positions(team,player,'SS','');
  IF (SELECT secondary_position FROM public.swl_v59_player_positions(team) WHERE player_id=player) IS NOT NULL THEN
    RAISE EXCEPTION 'La secundaria no es opcional';
  END IF;
  PERFORM public.swl_v56_edit_player_positions(team,player,'SS','2B');

  token := public.swl_v59_whatsapp_invitation('issue',team,player)->>'token';
  IF length(token)<>64 THEN RAISE EXCEPTION 'Sin token'; END IF;
  PERFORM set_config('request.jwt.claim.sub',unverified::text,true);
  BEGIN
    PERFORM public.swl_v59_whatsapp_invitation('request',p_secret=>token);
    RAISE EXCEPTION 'ERROR_TEST';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM<>'Confirma el correo de tu cuenta antes de continuar.' THEN RAISE; END IF;
  END;
  PERFORM set_config('request.jwt.claim.sub',other::text,true);
  BEGIN
    PERFORM public.swl_v59_player_positions(team);
    RAISE EXCEPTION 'ERROR_TEST';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    PERFORM public.swl_v59_whatsapp_invitation('approve',team,player,token);
    RAISE EXCEPTION 'ERROR_TEST';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  PERFORM set_config('request.jwt.claim.sub',player_account::text,true);
  BEGIN
    PERFORM public.swl_v59_whatsapp_invitation('request',p_secret=>sports_code);
    RAISE EXCEPTION 'ERROR_TEST';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM<>'Invitación inválida o vencida.' THEN RAISE; END IF;
  END;
  challenge := public.swl_v59_whatsapp_invitation('request',p_secret=>token)->>'challenge';
  IF length(challenge)<>64 OR EXISTS (SELECT FROM swl_private.player_identity) THEN
    RAISE EXCEPTION 'El canje inicial no debe vincular';
  END IF;
  BEGIN
    PERFORM public.swl_v59_whatsapp_invitation('request',p_secret=>token);
    RAISE EXCEPTION 'ERROR_TEST';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM<>'Invitación inválida, vencida o ya utilizada.' THEN RAISE; END IF;
  END;
  PERFORM set_config('request.jwt.claim.sub',manager::text,true);
  BEGIN
    PERFORM public.swl_v59_whatsapp_invitation('approve',team,player,token);
    RAISE EXCEPTION 'ERROR_TEST';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM<>'Código de confirmación inválido o vencido.' THEN RAISE; END IF;
  END;
  INSERT INTO swl_private.player_invitation VALUES(player_account,player,now()+interval '1 hour');
  BEGIN
    PERFORM public.swl_v59_whatsapp_invitation('approve',team,player,challenge);
    RAISE EXCEPTION 'ERROR_TEST';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE 'Existe una vinculación o una invitación por correo vigente.%' THEN RAISE; END IF;
  END;
  DELETE FROM swl_private.player_invitation;
  IF public.swl_v59_whatsapp_invitation('approve',team,player,challenge)->>'state' <> 'linked' THEN
    RAISE EXCEPTION 'No se confirmó el vínculo';
  END IF;
  IF (SELECT universal_id FROM public.players WHERE id=player) IS DISTINCT FROM sports_code
    OR NOT EXISTS(SELECT FROM swl_private.player_link_audit a WHERE a.actor=manager AND a.account_id=player_account)
    OR EXISTS(SELECT FROM swl_private.v59_whatsapp_invitation) THEN
    RAISE EXCEPTION 'Código, auditoría o consumo incorrectos';
  END IF;
  PERFORM set_config('request.jwt.claim.sub',player_account::text,true);
  IF (SELECT secondary_position FROM public.swl_v59_player_positions()) IS DISTINCT FROM '2B' THEN
    RAISE EXCEPTION 'La ficha propia no recuperó las posiciones';
  END IF;
  PERFORM set_config('request.jwt.claim.sub',manager::text,true);
  token := public.swl_v59_whatsapp_invitation('issue',team,second_player)->>'token';
  PERFORM set_config('request.jwt.claim.sub',player_account::text,true);
  BEGIN
    PERFORM public.swl_v59_whatsapp_invitation('request',p_secret=>token);
    RAISE EXCEPTION 'ERROR_TEST';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM<>'La cuenta o la ficha ya está vinculada.' THEN RAISE; END IF;
  END;
  PERFORM set_config('request.jwt.claim.sub',manager::text,true);
  PERFORM public.swl_v59_whatsapp_invitation('revoke',team,second_player);
  PERFORM set_config('request.jwt.claim.sub',other::text,true);
  BEGIN
    PERFORM public.swl_v59_whatsapp_invitation('request',p_secret=>token);
    RAISE EXCEPTION 'ERROR_TEST';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM<>'Invitación inválida, vencida o ya utilizada.' THEN RAISE; END IF;
  END;
  PERFORM set_config('request.jwt.claim.sub',manager::text,true);
  token := public.swl_v59_whatsapp_invitation('issue',team,second_player)->>'token';
  UPDATE swl_private.v59_whatsapp_invitation SET expires_at=now()-interval '1 second';
  PERFORM set_config('request.jwt.claim.sub',other::text,true);
  BEGIN
    PERFORM public.swl_v59_whatsapp_invitation('request',p_secret=>token);
    RAISE EXCEPTION 'ERROR_TEST';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM<>'Invitación inválida, vencida o ya utilizada.' THEN RAISE; END IF;
  END;
  IF has_table_privilege('authenticated','swl_private.v59_whatsapp_invitation','SELECT')
     OR has_function_privilege('anon','public.swl_v59_whatsapp_invitation(text,uuid,uuid,text)','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.swl_v59_whatsapp_invitation(text,uuid,uuid,text)','EXECUTE') THEN
    RAISE EXCEPTION 'ACL inesperada';
  END IF;
END;
$test$;
