-- Extraído como referencia. Las pruebas autorizables están en el archivo transaccional.
BEGIN;
DO $tests$
DECLARE
  account uuid := gen_random_uuid();
  outsider uuid := gen_random_uuid();
  player uuid := gen_random_uuid();
  home uuid := gen_random_uuid();
  away uuid := gen_random_uuid();
  sample uuid;
  sample_code text;
  payload jsonb;
  cursor_date timestamptz;
  cursor_id uuid;
  first_page jsonb;
  i integer;
BEGIN
  INSERT INTO swl_private.v57_participation_gate(id) VALUES(true) ON CONFLICT DO NOTHING;
  INSERT INTO auth.users(id) VALUES(account),(outsider);
  INSERT INTO public.teams(id,name,province,team_code,created_by) VALUES
    (home,'Prueba V58 Local','Prueba','SWL-999900',account),
    (away,'Prueba V58 Visitante','Prueba','SWL-999901',outsider);
  INSERT INTO public.team_admins(team_id,user_id) VALUES(home,account);
  INSERT INTO public.players(id,universal_id,first_name,last_name)
    VALUES(player,'SWL-9999','Pelotero','Prueba');
  INSERT INTO swl_private.player_identity(account_id,player_id) VALUES(account,player);
  FOR i IN 1..8 LOOP
    sample_code := 'SWL-'||(998900+i)::text;
    INSERT INTO public.swl_live_games(game_pin,status,home_team_id,away_team_id,created_by,
      home_manager_id,away_manager_id,created_at)
    VALUES(sample_code,CASE WHEN i<=6 THEN 'OFFICIAL' WHEN i=7 THEN 'CANCELLED' ELSE 'FINAL' END,
      home,away,account,account,outsider,'2026-01-01'::timestamptz)
    RETURNING id INTO sample;
    IF i<=6 THEN
      INSERT INTO public.swl_game_lineups(game_id,team_id,lineup,submitted_by)
        VALUES(sample,home,jsonb_build_array(jsonb_build_object('player_id',player,'order',1)),account);
    END IF;
  END LOOP;

  SET LOCAL ROLE authenticated;
  PERFORM set_config('request.jwt.claim.sub',account::text,true);
  payload := public.swl_v58_stats_page();
  IF payload->>'player_id' IS DISTINCT FROM player::text
    OR jsonb_array_length(payload->'games') <> 5
    OR EXISTS (SELECT FROM jsonb_array_elements(payload->'games') AS item WHERE item->'game'->>'status'<>'OFFICIAL')
  THEN RAISE EXCEPTION 'STATS_PLAYER_PAGE_FAILED'; END IF;
  first_page := payload->'games';
  cursor_date := (payload->'next'->>'date')::timestamptz;
  cursor_id := (payload->'next'->>'id')::uuid;
  IF jsonb_array_length(public.swl_v58_stats_page(NULL,NULL,NULL,'2026-02-01'::timestamptz)->'games') <> 0
     OR jsonb_array_length(public.swl_v58_stats_page(NULL,NULL,NULL,'2026-01-01'::timestamptz,'2026-01-02'::timestamptz,home)->'games') <> 5
  THEN RAISE EXCEPTION 'STATS_FILTER_FAILED'; END IF;
  payload := public.swl_v58_stats_page(NULL,cursor_date,cursor_id);
  IF jsonb_array_length(payload->'games')<>1 OR payload->'next'<>'null'::jsonb
     OR (SELECT count(DISTINCT item->'game'->>'id')
         FROM jsonb_array_elements(first_page || (payload->'games')) AS item)<>6 THEN
    RAISE EXCEPTION 'STATS_PLAYER_CURSOR_FAILED'; END IF;
  PERFORM set_config('request.jwt.claim.sub',outsider::text,true);
  BEGIN
    PERFORM public.swl_v58_stats_page();
    RAISE EXCEPTION 'STATS_UNLINKED_ACCESS_ALLOWED';
  EXCEPTION WHEN insufficient_privilege THEN
    IF SQLERRM <> 'STATS_PLAYER_NOT_LINKED' THEN RAISE; END IF;
  END;
  payload := public.swl_v58_stats_page(home);
  IF jsonb_array_length(payload->'games') <> 5 OR payload->'player_id' <> 'null'::jsonb
    OR payload::text LIKE '%"phone_number"%'
    OR payload::text LIKE '%"photo_path"%' THEN
    RAISE EXCEPTION 'STATS_TEAM_PROJECTION_FAILED'; END IF;
  BEGIN
    PERFORM public.swl_v58_stats_page(home,cursor_date,NULL);
    RAISE EXCEPTION 'STATS_INVALID_CURSOR_ACCEPTED';
  EXCEPTION WHEN invalid_parameter_value THEN NULL;
  END;
  RESET ROLE;
  IF has_function_privilege('anon','public.swl_v58_stats_page(uuid,timestamptz,uuid,timestamptz,timestamptz,uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'STATS_ANON_ALLOWED';
  END IF;
END;
$tests$;
ROLLBACK;
