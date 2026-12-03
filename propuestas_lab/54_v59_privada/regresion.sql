-- Solo para la base sintética. Se añade al borrador antes de su ROLLBACK.
SAVEPOINT pruebas_v59;
DO $test$
DECLARE
  home uuid := '10000000-0000-0000-0000-000000000001';
  away uuid := '10000000-0000-0000-0000-000000000002';
  manager uuid := '20000000-0000-0000-0000-000000000001';
  other_manager uuid := '20000000-0000-0000-0000-000000000002';
  owner uuid := '20000000-0000-0000-0000-000000000003';
  shortstop uuid := '30000000-0000-0000-0000-000000000001';
  first_base uuid := '30000000-0000-0000-0000-000000000002';
  batter uuid := '30000000-0000-0000-0000-000000000003';
  reserve uuid := '30000000-0000-0000-0000-000000000004';
  game uuid := '40000000-0000-0000-0000-000000000001';
  result jsonb;
  campaign jsonb;
BEGIN
  IF current_database() <> 'swl_v59_isolated' THEN RAISE EXCEPTION 'Base de ensayo inválida'; END IF;
  IF has_function_privilege('anon','public.swl_v59_event_fielding(uuid,bigint)','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.swl_v59_event_fielding(uuid,bigint)','EXECUTE')
     OR has_table_privilege('anon','swl_private.v59_fielding_event','SELECT')
     OR has_table_privilege('authenticated','swl_private.v59_fielding_event','SELECT')
     OR has_table_privilege('service_role','swl_private.v59_fielding_event','SELECT') THEN
    RAISE EXCEPTION 'ACL de créditos incorrecta';
  END IF;
  INSERT INTO auth.users VALUES (manager),(other_manager),(owner);
  INSERT INTO public.teams VALUES(home,'Local sintético'),(away,'Visitante sintético');
  INSERT INTO public.players VALUES
    (shortstop,'Defensor','Sintético','7','SWL-9991','SS','2B',NULL),
    (first_base,'Primera','Sintético','3','SWL-9992','1B',NULL,NULL),
    (batter,'Bateador','Sintético','9','SWL-9993','RF',NULL,NULL),
    (reserve,'Reserva','Sintético','8','SWL-9994','CF',NULL,NULL);
  INSERT INTO swl_private.player_identity VALUES (shortstop,owner);
  INSERT INTO public.swl_live_games VALUES (
    game,'SWL-999999','SCHEDULED',now(),0,1,true,NULL,6,false,
    home,away,other_manager,manager,0,0,0,0,0,0,'[]','[]',NULL
  );
  INSERT INTO public.swl_game_lineups VALUES
    (game,home,NULL,jsonb_build_object(shortstop::text,'SS',first_base::text,'1B'),
        NULL,jsonb_build_array(jsonb_build_object('player_id',shortstop))),
    (game,away,NULL,'{}',NULL,jsonb_build_array(jsonb_build_object('player_id',batter)));

  UPDATE public.swl_live_games SET status='IN_PROGRESS' WHERE id=game;
  INSERT INTO public.team_admins VALUES (away,manager,true),(home,other_manager,true);
  INSERT INTO public.swl_v56_runner_identity VALUES (game,1,0);
  IF NOT EXISTS (SELECT FROM swl_private.v57_participation p
    WHERE p.game_id=game AND p.team_id=home AND p.player_id=shortstop) THEN
    RAISE EXCEPTION 'El inicio no creó la participación defensiva';
  END IF;

  PERFORM set_config('request.jwt.claim.sub',other_manager::text,true);
  BEGIN
    PERFORM public.swl_v59_record_fielding_play(game,0,'OUT',batter,'{}',
      jsonb_build_array(jsonb_build_object('player_id',first_base,'position','1B','putouts',1,'assist',false,'errors',0)));
    RAISE EXCEPTION 'Se aceptó al mánager fuera de turno';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  PERFORM set_config('request.jwt.claim.sub',manager::text,true);
  BEGIN
    PERFORM public.swl_v59_record_fielding_play(game,0,'OUT',batter,'{}',
      jsonb_build_array(jsonb_build_object('player_id',first_base,'position','1B','putouts',2,'assist',false,'errors',0)));
    RAISE EXCEPTION 'Se aceptaron más créditos que outs';
  EXCEPTION WHEN invalid_parameter_value THEN NULL;
  END;
  IF (SELECT version FROM public.swl_live_games WHERE id=game) <> 0 OR
     EXISTS(SELECT FROM public.swl_game_events WHERE game_id=game) THEN
    RAISE EXCEPTION 'El fallo debía revertir también la jugada';
  END IF;

  UPDATE public.team_admins SET active=false WHERE team_id=away AND user_id=manager;
  BEGIN
    PERFORM public.swl_v59_record_fielding_play(game,0,'OUT',batter,'{}',
      jsonb_build_array(jsonb_build_object('player_id',first_base,'position','1B','putouts',1,'assist',false,'errors',0)));
    RAISE EXCEPTION 'La RPC ignoró un rol de mánager revocado';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  UPDATE public.team_admins SET active=true WHERE team_id=away AND user_id=manager;
  UPDATE public.swl_live_games SET swl_knockout_pending='{"fixture":true}' WHERE id=game;
  BEGIN
    PERFORM public.swl_v59_record_fielding_play(game,0,'OUT',batter,'{}',
      jsonb_build_array(jsonb_build_object('player_id',first_base,'position','1B','putouts',1,'assist',false,'errors',0)));
    RAISE EXCEPTION 'La RPC ignoró un knockout pendiente';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'KNOCKOUT_DECISION_PENDING' THEN RAISE; END IF;
  END;
  UPDATE public.swl_live_games SET swl_knockout_pending=NULL WHERE id=game;
  IF (SELECT version FROM public.swl_live_games WHERE id=game) <> 0
     OR EXISTS (SELECT FROM public.swl_game_events WHERE game_id=game)
     OR EXISTS (SELECT FROM swl_private.v59_fielding_event) THEN
    RAISE EXCEPTION 'Un bloqueo del motor dejó cambios deportivos';
  END IF;

  result := public.swl_v59_record_fielding_play(game,0,'ERROR',batter,'{}',
    jsonb_build_array(jsonb_build_object('player_id',shortstop,'position','SS','putouts',0,'assist',false,'errors',1)));
  IF result->>'version' <> '1' OR (SELECT home_errors FROM public.swl_live_games WHERE id=game) <> 1 OR
    NOT EXISTS (SELECT FROM public.swl_game_events e WHERE e.game_id=game AND e.event_type='ERROR'
      AND (SELECT f.credits FROM swl_private.v59_fielding_event f WHERE f.event_id=e.id) @> jsonb_build_array(jsonb_build_object('player_id',shortstop,'errors',1))) THEN
    RAISE EXCEPTION 'El error individual y colectivo deben quedar acreditados juntos';
  END IF;

  IF EXISTS (SELECT FROM public.swl_game_events e WHERE e.game_id=game AND e.event_data ? 'fielding_credits') THEN
    RAISE EXCEPTION 'Se filtraron créditos al JSON público';
  END IF;
  IF NOT (public.swl_v59_event_fielding(game,1) ? '1') THEN
    RAISE EXCEPTION 'El mánager del encuentro no ve créditos';
  END IF;
  PERFORM set_config('request.jwt.claim.sub',owner::text,true);
  IF NOT (public.swl_v59_event_fielding(game,1)->'1' @> jsonb_build_array(jsonb_build_object('player_id',shortstop))) THEN
    RAISE EXCEPTION 'El pelotero no ve su propio crédito';
  END IF;
  PERFORM set_config('request.jwt.claim.sub',batter::text,true);
  IF public.swl_v59_event_fielding(game,1) <> '{}'::jsonb THEN
    RAISE EXCEPTION 'El fanático vio un crédito sin consentimiento';
  END IF;
  PERFORM set_config('request.jwt.claim.sub','',true);
  IF public.swl_v59_event_fielding(game,1) <> '{}'::jsonb THEN
    RAISE EXCEPTION 'La proyección devolvió datos sin sesión';
  END IF;
  PERFORM set_config('request.jwt.claim.sub',manager::text,true);
  PERFORM public.swl_v59_record_fielding_play(game,1,'DOUBLE_PLAY',batter,'{"source":1}',
    jsonb_build_array(
      jsonb_build_object('player_id',shortstop,'position','SS','putouts',1,'assist',true,'errors',0),
      jsonb_build_object('player_id',first_base,'position','1B','putouts',1,'assist',false,'errors',0)
    )
  );
  BEGIN
    PERFORM public.swl_v59_record_fielding_play(game,1,'OUT',batter,'{}',
      jsonb_build_array(jsonb_build_object('player_id',first_base,'position','1B','putouts',1,'assist',false,'errors',0)));
    RAISE EXCEPTION 'El segundo dispositivo pudo reutilizar una versión anterior';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'El partido o la versión cambió antes de anotar.' THEN RAISE; END IF;
  END;
  INSERT INTO public.swl_game_events(game_id,version,actor_id,batting_team_id,inning,is_top,event_type,event_data)
    VALUES(game,3,manager,away,1,true,'UNDO_OUT','{"reverts_version":2}');
  IF NOT EXISTS (SELECT FROM public.swl_v56_runner_identity r
    WHERE r.game_id=game AND r.base=1 AND r.game_version=2) THEN
    RAISE EXCEPTION 'El trigger no sincronizó el corredor con la jugada';
  END IF;
  UPDATE public.swl_live_games SET version=3,is_top=false WHERE id=game;
  IF EXISTS (SELECT FROM public.swl_v56_runner_identity r WHERE r.game_id=game) THEN
    RAISE EXCEPTION 'El trigger conservó un corredor tras el cambio de mitad';
  END IF;
  UPDATE public.swl_game_lineups
    SET defensive_positions=jsonb_build_object(batter::text,'RF')
    WHERE game_id=game AND team_id=away;
  PERFORM set_config('request.jwt.claim.sub',other_manager::text,true);
  BEGIN
    PERFORM public.swl_v59_record_fielding_play(game,3,'OUT',shortstop,'{}',
      jsonb_build_array(jsonb_build_object('player_id',batter,'position','CF','putouts',1,'assist',false,'errors',0)));
    RAISE EXCEPTION 'Se admitió una posición que no estaba activa';
  EXCEPTION WHEN invalid_parameter_value THEN NULL;
  END;
  BEGIN
    UPDATE public.swl_game_lineups SET defensive_positions=jsonb_build_object(first_base::text,'CF')
      WHERE game_id=game AND team_id=away;
    RAISE EXCEPTION 'Se admitió un pelotero del equipo contrario';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'PELOTERO_EN_AMBOS_EQUIPOS' THEN RAISE; END IF;
  END;
  UPDATE public.swl_game_lineups
    SET defensive_positions=jsonb_build_object(reserve::text,'CF')
    WHERE game_id=game AND team_id=away;
  BEGIN
    PERFORM public.swl_v59_record_fielding_play(game,3,'OUT',shortstop,'{}',
      jsonb_build_array(jsonb_build_object('player_id',batter,'position','RF','putouts',1,'assist',false,'errors',0)));
    RAISE EXCEPTION 'Se admitió al defensor retirado';
  EXCEPTION WHEN invalid_parameter_value THEN NULL;
  END;
  PERFORM public.swl_v59_record_fielding_play(game,3,'OUT',shortstop,'{}',
    jsonb_build_array(jsonb_build_object('player_id',reserve,'position','CF','putouts',1,'assist',false,'errors',0)));
  IF NOT EXISTS (SELECT FROM public.swl_game_events e JOIN swl_private.v59_fielding_event f ON f.event_id=e.id
    WHERE e.game_id=game AND NOT e.is_top AND e.batting_team_id=home AND e.version=4
      AND f.credits @> jsonb_build_array(jsonb_build_object('position','CF','player_id',reserve))) THEN
    RAISE EXCEPTION 'El crédito no siguió al equipo y posición vigentes tras la sustitución';
  END IF;
  UPDATE public.swl_live_games SET status='OFFICIAL' WHERE id=game;
  result := public.swl_v59_spectator_box_source(game);
  IF NOT (result->'events' @> '[{"event_type":"DOUBLE_PLAY","event_data":{"fielding_credits":[]}}]'
    AND result->'events' @> '[{"event_type":"UNDO_OUT","event_data":{"reverts_version":2}}]') THEN
    RAISE EXCEPTION 'El Box Score necesita el DP y su reversión';
  END IF;

  IF EXISTS(SELECT FROM public.swl_v59_public_players('SWL-9991',NULL)) THEN
    RAISE EXCEPTION 'La ficha se publicó por defecto';
  END IF;
  PERFORM set_config('request.jwt.claim.sub',owner::text,true);
  PERFORM public.swl_v59_set_public_player(true);
  IF NOT EXISTS(SELECT FROM public.swl_v59_public_players('SWL-9991',NULL) WHERE id=shortstop) THEN
    RAISE EXCEPTION 'El buscador no devuelve la ficha publicada';
  END IF;
  result := public.swl_v59_public_player_stats_page(shortstop);
  IF jsonb_array_length(result->'games') <> 1 THEN
    RAISE EXCEPTION 'La ficha publicada no muestra el partido oficial';
  END IF;
  PERFORM set_config('request.jwt.claim.sub',batter::text,true);
  IF NOT (public.swl_v59_event_fielding(game,3) ? '1') THEN
    RAISE EXCEPTION 'No se proyectó el crédito consentido';
  END IF;
  PERFORM set_config('request.jwt.claim.sub',owner::text,true);
  PERFORM public.swl_v59_set_public_player(false);
  PERFORM set_config('request.jwt.claim.sub',batter::text,true);
  IF public.swl_v59_event_fielding(game,3) <> '{}'::jsonb THEN
    RAISE EXCEPTION 'La revocación no ocultó el crédito';
  END IF;
  PERFORM set_config('request.jwt.claim.sub',owner::text,true);
  IF EXISTS(SELECT FROM public.swl_v59_public_players(NULL,shortstop)) THEN
    RAISE EXCEPTION 'La ficha oculta quedó accesible por UUID';
  END IF;
  BEGIN
    PERFORM public.swl_v59_manage_sponsor();
    RAISE EXCEPTION 'Una cuenta ajena accedió al Backoffice';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  INSERT INTO swl_private.v59_ad_admin VALUES (owner);
  campaign := public.swl_v59_manage_sponsor(NULL,NULL,
    jsonb_build_object('name','Anuncio sintético','image_url','https://example.invalid/a.png',
      'whatsapp','18095550100','enabled',true,'starts_at',now()-interval '1 day','ends_at',now()+interval '1 day'));
  IF NOT EXISTS(SELECT FROM public.swl_v59_sponsor_campaigns(ARRAY[]::uuid[])
      WHERE whatsapp='18095550100' AND website IS NULL) THEN
    RAISE EXCEPTION 'No se publicó campaña de WhatsApp sin web';
  END IF;
  PERFORM public.swl_v59_manage_sponsor((campaign->>'id')::uuid,0,
    campaign || '{"enabled":false}');
  IF EXISTS(SELECT FROM public.swl_v59_sponsor_campaigns(ARRAY[]::uuid[])) THEN
    RAISE EXCEPTION 'Se publicó una campaña desactivada';
  END IF;
END;
$test$;
ROLLBACK TO SAVEPOINT pruebas_v59;
