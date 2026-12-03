-- LAB PostgreSQL 17.11 | swl_v53_inning_delta(jsonb,jsonb,integer,boolean,integer,integer,integer,integer) | md5(prosrc) 2f032cd9736dae4db7fd85f2075d3df5
CREATE OR REPLACE FUNCTION public.swl_v53_inning_delta(p_home jsonb, p_away jsonb, p_inning integer, p_is_top boolean, p_home_before integer, p_away_before integer, p_home_after integer, p_away_after integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
declare h jsonb := coalesce(p_home,'[]'::jsonb);
 a jsonb := coalesce(p_away,'[]'::jsonb);
 hs integer := 0; as_ integer := 0;
 x jsonb; d integer; i integer;
begin
 if jsonb_typeof(h)<>'array' or jsonb_typeof(a)<>'array' then raise exception 'INVALID_INNINGS'; end if;
 if p_inning is null or p_inning < 1 or p_inning > 100 then raise exception 'INVALID_INNING'; end if;
 if jsonb_array_length(h)>p_inning or jsonb_array_length(a)>p_inning then raise exception 'FUTURE_INNING'; end if;
 for x in select value from jsonb_array_elements(h) loop
  if jsonb_typeof(x)<>'number' or x::text !~ '^[0-9]+$' then raise exception 'INVALID_INNING_RUNS'; end if;
  hs:=hs+(x::text)::integer;
 end loop;
 for x in select value from jsonb_array_elements(a) loop
  if jsonb_typeof(x)<>'number' or x::text !~ '^[0-9]+$' then raise exception 'INVALID_INNING_RUNS'; end if;
  as_:=as_+(x::text)::integer;
 end loop;
 if hs<>p_home_before or as_<>p_away_before then raise exception 'INNING_TOTAL_MISMATCH'; end if;
 if p_home_after<p_home_before or p_away_after<p_away_before then raise exception 'NEGATIVE_RUN_DELTA'; end if;
 if (p_is_top and p_home_after<>p_home_before) or
    (not p_is_top and p_away_after<>p_away_before) then raise exception 'WRONG_BATTING_TEAM'; end if;
 while jsonb_array_length(h)<p_inning loop h:=h||'[0]'::jsonb; end loop;
 while jsonb_array_length(a)<p_inning loop a:=a||'[0]'::jsonb; end loop;
 if p_is_top then
  d:=p_away_after-p_away_before;
  a:=jsonb_set(a,array[(p_inning-1)::text],to_jsonb((a->>(p_inning-1))::integer+d));
 else
  d:=p_home_after-p_home_before;
  h:=jsonb_set(h,array[(p_inning-1)::text],to_jsonb((h->>(p_inning-1))::integer+d));
 end if;
 return jsonb_build_object('home_innings',h,'away_innings',a,'runs_added',d);
end $function$;

-- LAB PostgreSQL 17.11 | swl_v56_special_play(uuid,bigint,text,uuid,jsonb) | md5(prosrc) 1d6762a6fd9731595ab7f0bdb44c7374
CREATE OR REPLACE FUNCTION public.swl_v56_special_play(p_game_id uuid, p_expected_version bigint, p_action text, p_batter_id uuid, p_data jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  g public.swl_live_games%rowtype;
  team uuid;
  pitcher uuid;
  runner uuid;
  runner_text text;
  ghost uuid;
  players uuid[];
  moved uuid[] := array[null,null,null]::uuid[];
  keys text[] := array['first','second','third'];
  occupied boolean[];
  resulting boolean[];
  source int;
  dest int;
  destinations int[];
  runs int := 0;
  scoring_players uuid[] := ARRAY[]::uuid[];
  made int := 0;
  previous_dest int := 0;
  next_dest int;
  terminal boolean;
  plate boolean;
  batting_order jsonb;
  turn_order integer;
  lineup_revision bigint;
  details jsonb;
begin
  -- Rechazar solicitudes no autenticadas antes de interpretar datos externos.
  if auth.uid() is null then
    raise exception 'AUTH_REQUIRED' using errcode = '42501';
  end if;
  if p_data is null or jsonb_typeof(p_data) <> 'object' then
    raise exception 'Los datos de la jugada deben ser un objeto JSON.';
  end if;
  -- Evitar operaciones con bateador ausente o avances ambiguos.
  if p_action in ('DOUBLE_PLAY','SACRIFICE_FLY') and p_batter_id is null then
    raise exception 'La jugada requiere un bateador identificado.';
  end if;
  if p_action in ('RUNNER_MOVE','RUNNER_OUT','DOUBLE_PLAY','RUNNER_REPLACE')
      and (p_data ->> 'source') is null then
    raise exception 'La jugada requiere base de origen.';
  end if;
  -- Convertir los parámetros solo después de verificar el objeto JSON.
  -- Así los errores de tipo son explícitos y no fallan durante DECLARE.
  -- Validar TODOS los destinos antes de convertirlos a integer.
  -- JSON permite decimales, exponentes y cadenas arbitrarias; la RPC solo
  -- admite enteros de base (0 = home, 1..3 = bases). null es opcional.
  if exists (
    select 1 from jsonb_each(p_data) as field(key, value)
    where field.key = any(array['source','destination','first_to','second_to','third_to'])
      and field.value <> 'null'::jsonb
      and (
        jsonb_typeof(field.value) <> 'number'
        or field.value::text !~ '^[0-3]$'
      )
  ) then
    raise exception 'Las bases y destinos deben ser enteros entre 0 y 3.';
  end if;
  -- El jugador puede ser UUID o el marcador especial LAST_OUT solo para extras.
  -- Validar el texto antes de convertirlo a uuid (evita mensajes crípticos).
  if p_action in ('GHOST_RUNNER','RUNNER_REPLACE') then
    if jsonb_typeof(p_data -> 'player_id') <> 'string'
       or (p_data ->> 'player_id') is null
       or not (
         (p_action = 'GHOST_RUNNER' and btrim(p_data ->> 'player_id') = 'LAST_OUT')
         or (p_data ->> 'player_id') ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
       ) then
      raise exception 'Seleccione un jugador válido para esta jugada.';
    end if;
  end if;
  source := (p_data ->> 'source')::integer;
  dest := (p_data ->> 'destination')::integer;
  destinations := array[(p_data ->> 'first_to')::integer,
    (p_data ->> 'second_to')::integer,(p_data ->> 'third_to')::integer];
  g := public.swl_v56_lock_batting_turn(p_game_id, p_expected_version);
  if g.inning is null or g.inning < 1
      or g.outs is null or g.outs not between 0 and 2
      or g.balls is null or g.balls not between 0 and 3
      or g.strikes is null or g.strikes not between 0 and 2
      or g.home_runs is null or g.home_runs < 0
      or g.away_runs is null or g.away_runs < 0 then
    raise exception 'Estado de partido inválido para una jugada especial.';
  end if;
  team := case when g.is_top then g.away_team_id else g.home_team_id end;
  if p_action is null or p_action not in ('RUNNER_MOVE','RUNNER_OUT','RUNNER_REPLACE','GHOST_RUNNER','DOUBLE_PLAY','SACRIFICE_FLY') then
    raise exception 'Jugada especial inválida.';
  end if;
  -- No interpretar un JSON incompleto o nulo como bases vacías.
  if g.bases_state is null or jsonb_typeof(g.bases_state) <> 'object' then
    raise exception 'El estado de bases está incompleto o es inválido.';
  end if;
  if not (g.bases_state ?& array['first','second','third'])
      or (select count(*) from jsonb_object_keys(g.bases_state)) <> 3 then
    raise exception 'El estado de bases está incompleto o es inválido.';
  end if;
  if exists (select 1 from jsonb_each(g.bases_state) e
      where not (e.key = any(keys)) or jsonb_typeof(e.value) <> 'boolean') then
    raise exception 'El formato de bases instalado requiere revisar el adaptador.';
  end if;
  occupied := array[coalesce(g.bases_state -> 'first' = 'true'::jsonb,false),
    coalesce(g.bases_state -> 'second' = 'true'::jsonb,false),
    coalesce(g.bases_state -> 'third' = 'true'::jsonb,false)];
  resulting := occupied;
  players := g.swl_base_players;
  perform public.swl_v56_validate_base_players(occupied,players);
  ghost := g.swl_ghost_player;
  plate := p_action in ('SACRIFICE_FLY','DOUBLE_PLAY');
  if plate then
    if p_batter_id = any(players) then
      raise exception 'El bateador ya figura como corredor.';
    end if;
    select lineup into strict batting_order from public.swl_game_lineups
      where game_id = g.id and team_id = team;
    select next_order into turn_order from public.swl_game_batting_turns
      where game_id = g.id and team_id = team;
    turn_order := coalesce(turn_order,1);
    if p_batter_id is null or not exists (
        select 1 from jsonb_array_elements(batting_order) as slot(item)
        where coalesce(slot.item ->> 'order', slot.item ->> 'batting_order') = turn_order::text
          and slot.item ->> 'player_id' = p_batter_id::text) then
      raise exception 'El bateador cambió.';
    end if;
  end if;
  if p_action = 'RUNNER_REPLACE' then
    if source is null or source not between 1 and 3 or not occupied[source] or players[source] is null then
      raise exception 'Falta la identidad confirmada del corredor.';
    end if;
    -- El identificador del sustituto proviene del cliente: validar antes del cast.
    -- No aceptar LAST_OUT en sustituciones; es exclusivo del corredor fantasma.
    runner_text := p_data ->> 'player_id';
    if runner_text is null or runner_text !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
      raise exception 'Seleccione un jugador sustituto con identificador válido.';
    end if;
    runner := runner_text::uuid;
    if runner = any(players) then raise exception 'El sustituto ya ocupa una base.'; end if;
    select lineup, revision into strict batting_order, lineup_revision from public.swl_game_lineups
      where game_id = g.id and team_id = team;
    select coalesce(slot.item ->> 'order', slot.item ->> 'batting_order')::integer into turn_order
      from jsonb_array_elements(batting_order) as slot(item)
      where slot.item ->> 'player_id' = players[source]::text;
    if turn_order is null then raise exception 'El corredor no pertenece al turno activo.'; end if;
    if exists (select 1 from public.swl_game_lineups l
        where l.game_id = g.id and l.team_id = team and l.pitcher_id is not null) then
      perform public.swl_v56_substitute_batter(g.id,team,turn_order,players[source],runner,lineup_revision,g.version);
    else
      perform public.swl_v53_substitute_batter(g.id,team,turn_order,players[source],runner,lineup_revision,g.version);
    end if;
    update public.swl_live_games set swl_base_players = array_replace(swl_base_players, players[source], runner),
      swl_ghost_player = case when swl_ghost_player = players[source] then runner else swl_ghost_player end
      where id = g.id;
    return;
  end if;
  if p_action in ('RUNNER_MOVE','RUNNER_OUT','DOUBLE_PLAY') then
    if source is null or source not between 1 and 3 or not occupied[source] then
      raise exception 'No hay corredor en la base de origen.';
    end if;
    runner := players[source];
    if runner is null and p_action in ('RUNNER_MOVE','RUNNER_OUT','DOUBLE_PLAY') then
      raise exception 'Confirme la identidad del corredor antes de registrar la jugada.';
    end if;
    if p_action = 'RUNNER_MOVE' then
      if dest is null or dest not between 0 and 3 or source = dest or (dest <> 0 and dest < source) then raise exception 'Destino inválido: no se permite retroceder de base.'; end if;
      next_dest := case when dest = 0 then 4 else dest end;
      for i in least(source,next_dest)..least(3,greatest(source,next_dest)) loop
        if i <> source and occupied[i] then raise exception 'Hay un corredor en el trayecto.'; end if;
      end loop;
      if dest = 0 then
        runs := 1;
        scoring_players := array_append(scoring_players, runner);
      else
        if resulting[dest] then
          raise exception 'La base de destino ya está ocupada.';
        end if;
        resulting[dest] := true;
        players[dest] := runner;
      end if;
    else
      -- RUNNER_OUT: destination=0 identifica out en home, nunca carrera.
      -- Para otros outs, destination identifica la base donde ocurrió.
      if p_action = 'RUNNER_OUT' and (dest is null or dest not between 0 and 3
          or (dest > 0 and dest < source)) then
        raise exception 'Indique la base del out (0 = home); no se permite retroceder.';
      end if;
      -- DOUBLE_PLAY registra el out del bateador y el de un corredor existente.
      -- No se suman carreras por esta acción.
      made := case when p_action = 'DOUBLE_PLAY' then 2 else 1 end;
    end if;
    resulting[source] := false;
    players[source] := null;
  elsif p_action = 'SACRIFICE_FLY' then
    if g.outs >= 2 or not occupied[3] or players[3] is null
       or destinations[3] is distinct from 0 then
      raise exception 'El sacrificio requiere carrera desde tercera y menos de dos outs.';
    end if;
    resulting := array[false,false,false];
    -- Procesar desde tercera hacia primera. El corredor adelantado debe
    -- terminar por delante del que viene detras; home se representa como 4.
    previous_dest := 4;
    for i in reverse 3..1 loop
      dest := destinations[i];
      if occupied[i] is distinct from (dest is not null)
          or (dest is not null and (dest < 0 or dest > 3 or (dest > 0 and dest < i))) then
        raise exception 'Avance invalido.';
      end if;
      if occupied[i] then
        next_dest := case when dest = 0 then 4 else dest end;
        if next_dest > previous_dest or (next_dest = previous_dest and next_dest <> 4) then
          raise exception 'Los corredores no pueden rebasarse ni ocupar la misma base.';
        end if;
        previous_dest := next_dest;
        if dest = 0 then
          runs := runs + 1;
          scoring_players := array_append(scoring_players, players[i]);
        else
          resulting[dest] := true;
          moved[dest] := players[i];
        end if;
      end if;
    end loop;
    players := moved;
    made := 1;
  elsif p_action = 'GHOST_RUNNER' then
    if g.swl_regulation_innings is null or g.swl_regulation_innings < 1
       or g.swl_allow_roster_ghost is null
       or g.inning <= g.swl_regulation_innings
       or occupied[1] or occupied[2] or occupied[3]
       or g.outs <> 0 or g.balls <> 0 or g.strikes <> 0 then
      raise exception 'El corredor fantasma requiere el inicio de una media entrada extra y bases vacías.';
    end if;
    if exists (select 1 from public.swl_game_events where game_id = g.id and inning = g.inning
      and is_top = g.is_top) then
      raise exception 'Ya se colocó un corredor fantasma en esta media entrada.';
    end if;
    if btrim(p_data ->> 'player_id') = 'LAST_OUT' then
      -- Leer primero como texto: un evento histórico incompleto no debe
      -- provocar una excepción de conversión a UUID.
      select case when event_type::text in ('RUNNER_OUT','DOUBLE_PLAY','HIT')
          then coalesce(nullif(btrim(event_data ->> 'last_out_player_id'), ''),
                        nullif(btrim(event_data ->> 'runner_id'), ''),
                        nullif(btrim(event_data ->> 'out_runner_id'), ''))
          else coalesce(nullif(btrim(event_data ->> 'last_out_player_id'), ''),
                        nullif(btrim(event_data ->> 'batter_id'), '')) end
        into runner_text
        from public.swl_game_events
        where game_id = g.id and batting_team_id = team and
          (event_type::text in ('OUT','RUNNER_OUT','SACRIFICE_FLY','DOUBLE_PLAY')
           or (event_type::text = 'HIT' and event_data -> 'third_out' = 'true'::jsonb)
           or (event_type::text = 'STRIKE'
               and event_data -> 'plate_appearance_completed' = 'true'::jsonb))
        order by version desc nulls last, id desc limit 1;
      -- Normalizar también el valor seleccionado del historial: el cast y
      -- la expresión regular deben comprobar exactamente el mismo texto.
      runner_text := nullif(btrim(runner_text), '');
      if runner_text is null
         or runner_text !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
        raise exception 'No se pudo identificar al jugador del último out. Seleccione un corredor del roster.';
      end if;
      runner := runner_text::uuid;
    else
      runner := (p_data ->> 'player_id')::uuid;
    end if;
    if not g.swl_allow_roster_ghost and not exists (
        select 1 from public.swl_game_lineups l, jsonb_array_elements(l.lineup) slot
        where l.game_id = g.id and l.team_id = team and slot ->> 'player_id' = runner::text) then
      raise exception 'Este torneo requiere un jugador del lineup activo.';
    end if;
    if runner is null or runner = any(players) or
        (occupied[1] and players[1] is null) or (occupied[3] and players[3] is null)
        or not exists (select 1 from public.rosters r where r.team_id = team
          and r.player_id = runner and r.removed_at is null) then
      raise exception 'Identidad del corredor no elegible o no confirmada.';
    end if;
    resulting[2] := true;
    players[2] := runner;
    ghost := runner;
  else
    raise exception 'Acción especial sin rama de procesamiento: %', p_action;
  end if;
  -- No permitir un doble play que intente producir un cuarto out.
  if p_action = 'DOUBLE_PLAY' and g.outs > 1 then
    raise exception 'No se puede registrar doble play con dos outs.';
  end if;
  if p_action in ('RUNNER_OUT','DOUBLE_PLAY') and runner is null then
    raise exception 'Se requiere identificar al corredor retirado en la doble matanza.';
  end if;
  -- En una doble matanza el bateador y el corredor son dos outs distintos.
  -- No permitir que el mismo pelotero figure en ambos roles.
  if p_action = 'DOUBLE_PLAY' and runner = p_batter_id then
    raise exception 'El bateador y el corredor retirado deben ser distintos.';
  end if;
  if g.outs+made > 3 then raise exception 'La jugada supera los tres outs.'; end if;
  terminal := g.outs+made = 3;
  perform public.swl_v56_validate_base_players(resulting,players);
  update public.swl_live_games set version = g.version+1, updated_at = now(),
    outs = case when terminal then 0 else g.outs+made end,
    inning = g.inning + case when terminal and not g.is_top then 1 else 0 end,
    is_top = case when terminal then not g.is_top else g.is_top end,
    balls = case when plate or terminal then 0 else g.balls end,
    strikes = case when plate or terminal then 0 else g.strikes end,
    away_runs = g.away_runs + case when g.is_top then runs else 0 end,
    home_runs = g.home_runs + case when g.is_top then 0 else runs end,
    away_innings = case when g.is_top then public.swl_v56_add_inning_runs(g.away_innings,g.inning,runs) else g.away_innings end,
    home_innings = case when not g.is_top then public.swl_v56_add_inning_runs(g.home_innings,g.inning,runs) else g.home_innings end,
    bases_state = jsonb_build_object('first',not terminal and resulting[1],
      'second',not terminal and resulting[2],'third',not terminal and resulting[3]),
    swl_base_players = case when terminal then array[null,null,null]::uuid[] else players end,
    swl_ghost_player = case when not terminal and ghost = any(players) then ghost end
    where id = g.id;
  if plate then
    insert into public.swl_game_batting_turns(game_id,team_id,next_order)
      values(g.id,team,turn_order % jsonb_array_length(batting_order)+1)
      on conflict (game_id,team_id) do update set next_order = excluded.next_order;
  end if;
  details := p_data || jsonb_build_object('plate_appearance_completed',plate,'batter_id',p_batter_id,
    'runner_id',runner, 'runs',runs, 'scoring_player_ids',to_jsonb(scoring_players), 'outs',made,'sf',case when p_action = 'SACRIFICE_FLY' then 1 else 0 end,
    'ab',case when p_action = 'DOUBLE_PLAY' then 1 else 0 end,
    'rbi',case when p_action = 'SACRIFICE_FLY' then runs else 0 end,
    'last_out_player_id', case when p_action in ('RUNNER_OUT','DOUBLE_PLAY') then runner
      when p_action = 'SACRIFICE_FLY' then p_batter_id end);
  insert into public.swl_game_events(game_id,actor_id,batting_team_id,inning,is_top,event_type,event_data,version)
    values(g.id,auth.uid(),team,g.inning,g.is_top,p_action,details,g.version+1);
  select pitcher_id into pitcher from public.swl_game_lineups where game_id = g.id
    and team_id = (case when g.is_top then g.home_team_id else g.away_team_id end);
  perform public.swl_v56_accumulate_pitching(g,pitcher,p_action);
  perform public.swl_v56_close_after_play(g);
end;
$function$;

-- LAB PostgreSQL 17.11 | swl_v56_accumulate_pitching(swl_live_games,uuid,text) | md5(prosrc) 59c419398b52e513cc9dafdf0d3795c6
CREATE OR REPLACE FUNCTION public.swl_v56_accumulate_pitching(prior swl_live_games, p_pitcher_id uuid, p_action text)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE latest public.swl_live_games%rowtype; made integer;
BEGIN
 SELECT * INTO STRICT latest FROM public.swl_live_games WHERE id=prior.id;
 IF latest.version IS DISTINCT FROM prior.version+1 THEN RAISE EXCEPTION 'La anotación no generó la versión esperada.'; END IF;
 IF p_pitcher_id IS NULL THEN RETURN; END IF;
 made := CASE WHEN latest.is_top IS DISTINCT FROM prior.is_top OR latest.inning IS DISTINCT FROM prior.inning THEN 3-prior.outs ELSE latest.outs-prior.outs END;
 IF made<0 OR made>3 THEN RAISE EXCEPTION 'Cantidad inválida de outs para el lanzador.'; END IF;
 INSERT INTO public.swl_v56_pitching_events(game_id,version,pitcher_id,outs,strikes_out,walks,hits)
 VALUES(prior.id,latest.version,p_pitcher_id,made,
 CASE WHEN p_action='STRIKE' AND prior.strikes=2 THEN 1 ELSE 0 END,
 CASE WHEN p_action='BALL' AND prior.balls=3 THEN 1 ELSE 0 END,
 CASE WHEN p_action='HIT' THEN 1 ELSE 0 END);
END $function$;

-- LAB PostgreSQL 17.11 | swl_v56_validate_base_players(boolean[],uuid[]) | md5(prosrc) cd6ab52b2b585f4bda2a893966d5fe69
CREATE OR REPLACE FUNCTION public.swl_v56_validate_base_players(occupied boolean[], players uuid[])
 RETURNS void
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
BEGIN
 IF array_length(players,1) IS DISTINCT FROM 3 OR array_lower(players,1) IS DISTINCT FROM 1 OR array_ndims(players) IS DISTINCT FROM 1 THEN
  RAISE EXCEPTION 'Mapa de identidades de bases inválido.';
 END IF;
 FOR i IN 1..3 LOOP
  IF players[i] IS NOT NULL AND occupied[i] IS NOT TRUE THEN RAISE EXCEPTION 'Una identidad conocida exige una base ocupada.'; END IF;
 END LOOP;
 IF EXISTS(SELECT 1 FROM unnest(players) id WHERE id IS NOT NULL GROUP BY id HAVING count(*)>1) THEN
  RAISE EXCEPTION 'Un corredor no puede ocupar dos bases.';
 END IF;
END $function$;

-- LAB PostgreSQL 17.11 | swl_v56_add_inning_runs(jsonb,integer,integer) | md5(prosrc) 0250450b0201fc53a1456649d0d4dd54
CREATE OR REPLACE FUNCTION public.swl_v56_add_inning_runs(p_totals jsonb, p_inning integer, p_runs integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
DECLARE totals jsonb := coalesce(p_totals,'[]'::jsonb); idx integer := p_inning-1; current_runs integer;
BEGIN
 IF p_inning NOT BETWEEN 1 AND 100 OR p_runs IS NULL OR p_runs<0 OR jsonb_typeof(totals)<>'array' THEN
  RAISE EXCEPTION 'Entrada o carreras inválidas.';
 END IF;
 WHILE jsonb_array_length(totals)<p_inning LOOP totals:=totals||'0'::jsonb; END LOOP;
 IF jsonb_typeof(totals->idx)<>'number' THEN RAISE EXCEPTION 'Marcador por entrada inválido.'; END IF;
 current_runs:=(totals->>idx)::integer;
 IF current_runs<0 THEN RAISE EXCEPTION 'Carreras previas inválidas.'; END IF;
 RETURN jsonb_set(totals,ARRAY[idx::text],to_jsonb(current_runs+p_runs));
END $function$;

-- LAB PostgreSQL 17.11 | swl_v56_close_after_play(swl_live_games) | md5(prosrc) 91d1325e0209a21f8bc53d55db2951ea
CREATE OR REPLACE FUNCTION public.swl_v56_close_after_play(prior swl_live_games)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
 latest public.swl_live_games%rowtype;
 half_ended boolean;
 lead integer;
 threshold integer;
 reason text;
BEGIN
 SELECT * INTO STRICT latest FROM public.swl_live_games WHERE id=prior.id FOR UPDATE;
 IF latest.version IS DISTINCT FROM prior.version+1 THEN RAISE EXCEPTION 'La jugada no generó la versión esperada.'; END IF;
 IF latest.status::text IS DISTINCT FROM 'IN_PROGRESS' THEN RETURN; END IF;
 IF prior.is_top IS NULL OR latest.is_top IS NULL OR prior.inning IS NULL OR latest.inning IS NULL THEN RAISE EXCEPTION 'No se pudo identificar la media entrada.'; END IF;
 half_ended := latest.is_top <> prior.is_top;
 IF latest.inning <> prior.inning+(CASE WHEN half_ended AND NOT prior.is_top THEN 1 ELSE 0 END) THEN RAISE EXCEPTION 'Transición de media entrada incompatible con el marcador.'; END IF;
 lead := latest.home_runs-latest.away_runs;
 threshold := CASE WHEN prior.inning=3 THEN latest.swl_super_margin WHEN prior.inning>=4 THEN latest.swl_knockout_margin ELSE NULL END;
 IF coalesce(threshold,0)>0 AND
 latest.swl_knockout_mode <> 'DISABLED' AND prior.inning > latest.swl_knockout_waived_through AND
 (CASE WHEN prior.is_top THEN half_ended AND lead>=threshold
 ELSE lead>=threshold OR (half_ended AND lead<=-threshold) END) AND
 (latest.swl_knockout_waived_through=0 OR (half_ended AND NOT prior.is_top)) THEN
  reason := CASE WHEN prior.inning=3 THEN 'Súper knockout' ELSE 'Knockout' END;
 ELSIF prior.inning>=latest.swl_regulation_innings THEN
  IF (prior.is_top AND half_ended AND lead>0)
  OR (NOT prior.is_top AND (lead>0 OR (half_ended AND lead<0))) THEN
   reason := 'Final reglamentario';
  END IF;
 END IF;
 IF reason IN ('Súper knockout','Knockout') AND latest.swl_knockout_mode='CONSULT' THEN
  UPDATE public.swl_live_games SET swl_knockout_pending=jsonb_build_object(
    'reason',reason,'inning',prior.inning,'top',prior.is_top,'half_ended',half_ended,
    'difference',abs(lead),'home_continue',false,'away_continue',false),
    swl_finish_requested_by=NULL WHERE id=prior.id;
  IF latest.swl_finish_requested_by IS NOT NULL THEN
    INSERT INTO public.swl_v56_match_decisions(game_id,version,action,actor_id)
    VALUES(prior.id,latest.version,'INVALIDATED',auth.uid());
  END IF;
  INSERT INTO swl_private.v57_knockout_audit(game_id,version,actor_id,action)
    VALUES(prior.id,latest.version,auth.uid(),'PENDING');
  RETURN;
 END IF;
 IF reason IS NOT NULL THEN
  UPDATE public.swl_live_games SET status='FINAL',inning=prior.inning,is_top=prior.is_top,
   swl_finish_reason=reason,swl_final_half_completed=half_ended,swl_finish_requested_by=NULL WHERE id=prior.id;
  INSERT INTO public.swl_v56_match_decisions(game_id,version,action,actor_id)
   VALUES(prior.id,latest.version,'AUTO',auth.uid());
 ELSIF latest.swl_finish_requested_by IS NOT NULL THEN
  UPDATE public.swl_live_games SET swl_finish_requested_by=NULL WHERE id=prior.id;
  INSERT INTO public.swl_v56_match_decisions(game_id,version,action,actor_id)
   VALUES(prior.id,latest.version,'INVALIDATED',auth.uid());
 END IF;
END $function$;

-- LAB PostgreSQL 17.11 | swl_v56_sync_runner_identity_version() | md5(prosrc) c367c92c1b2b82c2d4986fb23bb8f891
CREATE OR REPLACE FUNCTION public.swl_v56_sync_runner_identity_version()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
 IF NEW.version IS DISTINCT FROM OLD.version THEN
   IF NEW.bases_state IS DISTINCT FROM OLD.bases_state
      OR NEW.is_top IS DISTINCT FROM OLD.is_top
      OR NEW.inning IS DISTINCT FROM OLD.inning THEN
      DELETE FROM public.swl_v56_runner_identity WHERE game_id=NEW.id;
   ELSE
      UPDATE public.swl_v56_runner_identity SET game_version=NEW.version WHERE game_id=NEW.id;
   END IF;
 END IF;
 RETURN NEW;
END $function$;

-- LAB PostgreSQL 17.11 | swl_v57_undo_last_out(uuid,bigint) | md5(prosrc) b286f7e1d71e80479d43fc920a3a10a9
CREATE OR REPLACE FUNCTION public.swl_v57_undo_last_out(p_game_id uuid, p_expected_version bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE g public.swl_live_games%ROWTYPE; e public.swl_game_events%ROWTYPE; t integer; p public.swl_v56_pitching_events%ROWTYPE; v_actor uuid := (SELECT auth.uid()); v_team uuid;
BEGIN
 SELECT * INTO g FROM public.swl_live_games WHERE id=p_game_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'GAME_NOT_FOUND'; END IF;
 IF v_actor IS NOT NULL AND g.version IS NOT DISTINCT FROM p_expected_version THEN
   SELECT * INTO e FROM public.swl_game_events WHERE game_id=g.id AND version=g.version;
   IF FOUND AND e.event_type='DOUBLE_PLAY' THEN
     RETURN swl_private.v57_undo_dp(g,e,v_actor);
   END IF;
 END IF;
 IF v_actor IS NULL OR g.status<>'IN_PROGRESS' OR g.version IS DISTINCT FROM p_expected_version THEN RAISE EXCEPTION 'GAME_STATE_CHANGED'; END IF;
 v_team:=CASE WHEN g.is_top THEN g.away_team_id ELSE g.home_team_id END;
 IF v_actor IS DISTINCT FROM (CASE WHEN g.is_top THEN g.away_manager_id ELSE g.home_manager_id END)
 OR public.swl_can_manage_roster(v_team) IS DISTINCT FROM true THEN
 RAISE EXCEPTION 'NOT_BATTING_MANAGER' USING ERRCODE='42501'; END IF;
 SELECT * INTO e FROM public.swl_game_events WHERE game_id=g.id AND version=g.version FOR UPDATE;
 IF NOT FOUND OR e.event_type<>'OUT' OR e.event_data->>'scope'<>'basic_counters'
 OR e.inning IS DISTINCT FROM g.inning OR e.is_top IS DISTINCT FROM g.is_top
 OR g.outs NOT BETWEEN 1 AND 2 OR g.balls<>0 OR g.strikes<>0
 OR (e.event_data->>'batting_order') !~ '^[0-9]+$' THEN
 RAISE EXCEPTION 'ONLY_LAST_SIMPLE_OUT_CAN_BE_UNDONE'; END IF;
 SELECT next_order INTO t FROM public.swl_game_batting_turns WHERE game_id=g.id AND team_id=v_team FOR UPDATE;
 IF t IS DISTINCT FROM (
   SELECT CASE WHEN (e.event_data->>'batting_order')::integer=jsonb_array_length(l.lineup)
   THEN 1 ELSE (e.event_data->>'batting_order')::integer+1 END
   FROM public.swl_game_lineups l WHERE l.game_id=g.id AND l.team_id=v_team
 ) THEN
 RAISE EXCEPTION 'BATTING_TURN_CHANGED'; END IF;
 SELECT * INTO p FROM public.swl_v56_pitching_events WHERE game_id=g.id AND version=g.version FOR UPDATE;
 IF NOT FOUND OR p.outs<>1 OR p.strikes_out<>0 OR p.hits<>0 OR p.walks<>0 THEN
 RAISE EXCEPTION 'PITCHING_STATS_MISMATCH'; END IF;
 UPDATE public.swl_live_games SET outs=g.outs-1,version=g.version+1,updated_at=now() WHERE id=g.id;
 UPDATE public.swl_game_batting_turns SET next_order=(e.event_data->>'batting_order')::integer,updated_at=now() WHERE game_id=g.id AND team_id=v_team;
 DELETE FROM public.swl_v56_pitching_events WHERE game_id=g.id AND version=g.version;
 INSERT INTO public.swl_game_events(game_id,actor_id,batting_team_id,inning,is_top,event_type,event_data,version)
 VALUES(g.id,v_actor,v_team,g.inning,g.is_top,'UNDO_OUT',jsonb_build_object('reverts_version',g.version,'previous_version',g.version,'restored_batting_order',(e.event_data->>'batting_order')::integer,'outs_before',g.outs,'outs_after',g.outs-1),g.version+1);
 RETURN jsonb_build_object('id',g.id,'version',g.version+1,'action','UNDO_OUT','outs',g.outs-1);
END $function$;

-- LAB PostgreSQL 17.11 | swl_v57_double_play(uuid,bigint,integer) | md5(prosrc) 3c987f7cfba55b221a0d4d906ad12efa
CREATE OR REPLACE FUNCTION public.swl_v57_double_play(p_game_id uuid, p_expected_version bigint, p_source integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE g public.swl_live_games%ROWTYPE; team uuid; lineup jsonb; turn_number integer; batter uuid; runner uuid; new_outs integer; new_inning integer; new_top boolean; pitcher uuid; occupied boolean[];
BEGIN
 IF p_source IS NULL OR p_source NOT BETWEEN 1 AND 3 THEN RAISE EXCEPTION 'INVALID_RUNNER_SOURCE'; END IF;
 g:=public.swl_v56_lock_batting_turn(p_game_id,p_expected_version);
 IF g.outs>1 THEN RAISE EXCEPTION 'DOUBLE_PLAY_REQUIRES_FEWER_THAN_TWO_OUTS'; END IF;
 occupied:=public.swl_v56_base_occupancy(g.bases_state);
 IF occupied[p_source] IS DISTINCT FROM true THEN RAISE EXCEPTION 'RUNNER_NOT_ON_BASE'; END IF;
 IF (SELECT count(*) FROM unnest(occupied) x WHERE x)=1 IS NOT TRUE THEN RAISE EXCEPTION 'DOUBLE_PLAY_OTHER_RUNNERS_NOT_SUPPORTED'; END IF;
 PERFORM public.swl_v56_validate_base_players(occupied,g.swl_base_players);
 runner:=g.swl_base_players[p_source];
 team:=CASE WHEN g.is_top THEN g.away_team_id ELSE g.home_team_id END;
 SELECT l.lineup INTO lineup FROM public.swl_game_lineups l WHERE l.game_id=g.id AND l.team_id=team;
 IF lineup IS NULL OR jsonb_typeof(lineup)<>'array' OR jsonb_array_length(lineup) NOT BETWEEN 9 AND 13 THEN RAISE EXCEPTION 'LINEUP_REQUIRED'; END IF;
 SELECT next_order INTO turn_number FROM public.swl_game_batting_turns WHERE game_id=g.id AND team_id=team FOR UPDATE;
 IF turn_number IS NULL OR turn_number NOT BETWEEN 1 AND jsonb_array_length(lineup) THEN RAISE EXCEPTION 'INVALID_BATTING_TURN'; END IF;
 batter:=(lineup->(turn_number-1)->>'player_id')::uuid;
 IF batter IS NULL OR batter=runner THEN RAISE EXCEPTION 'INVALID_BATTER'; END IF;
 new_outs:=g.outs+2;new_top:=g.is_top;new_inning:=g.inning;
 IF new_outs=3 THEN
   new_outs:=0;
   IF g.is_top THEN new_top:=false; ELSE new_top:=true;new_inning:=g.inning+1; END IF;
 END IF;
 INSERT INTO swl_private.v57_dp_undo_state(game_id,version,prior,cursor_before,runner_identity,snapshot_schema)
 VALUES(g.id,g.version+1,to_jsonb(g),(SELECT next_order FROM public.swl_game_batting_turns WHERE game_id=g.id AND team_id=team),
   (SELECT to_jsonb(r) FROM public.swl_v56_runner_identity r WHERE r.game_id=g.id),2);
 UPDATE public.swl_live_games SET outs=new_outs,balls=0,strikes=0,inning=new_inning,is_top=new_top,
 bases_state='{"first":false,"second":false,"third":false}'::jsonb,
 swl_base_players=ARRAY[NULL,NULL,NULL]::uuid[],swl_ghost_player=NULL,
 version=g.version+1,updated_at=now() WHERE id=g.id;
 UPDATE public.swl_game_batting_turns SET next_order=CASE WHEN turn_number=jsonb_array_length(lineup) THEN 1 ELSE turn_number+1 END,updated_at=now()
 WHERE game_id=g.id AND team_id=team;
 SELECT pitcher_id INTO pitcher FROM public.swl_game_lineups WHERE game_id=g.id AND team_id=(CASE WHEN g.is_top THEN g.home_team_id ELSE g.away_team_id END);
 INSERT INTO public.swl_game_events(game_id,actor_id,batting_team_id,inning,is_top,event_type,event_data,version)
 VALUES(g.id,auth.uid(),team,g.inning,g.is_top,'DOUBLE_PLAY',
 jsonb_build_object('scope','double_play','pitcher_id',pitcher,'previous_version',g.version,'batter_id',batter,'runner_id',runner,
 'source',p_source,'outs_added',2,'batting_order',turn_number,'runs',0),g.version+1);

 PERFORM public.swl_v56_accumulate_pitching(g,pitcher,'OUT');
 PERFORM public.swl_v56_close_after_play(g);
 RETURN jsonb_build_object('id',g.id,'version',g.version+1,'action','DOUBLE_PLAY','outs_added',2,'half_ended',g.outs=1);
END $function$;

-- LAB PostgreSQL 17.11 | swl_private.v57_undo_dp(swl_live_games,swl_game_events,uuid) | md5(prosrc) 536251f624b506e6352e79eda7d6c1c8
CREATE OR REPLACE FUNCTION swl_private.v57_undo_dp(g swl_live_games, e swl_game_events, v_actor uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE saved swl_private.v57_dp_undo_state%ROWTYPE;
 prior public.swl_live_games%ROWTYPE;
 credit public.swl_v56_pitching_events%ROWTYPE;
 team uuid;
BEGIN
 SELECT * INTO saved FROM swl_private.v57_dp_undo_state
 WHERE game_id=g.id AND version=g.version;
 IF NOT FOUND THEN RAISE EXCEPTION 'DP_UNDO_SNAPSHOT_UNAVAILABLE'; END IF;
 IF saved.snapshot_schema NOT IN (1,2)
  OR NOT (saved.prior ?& ARRAY['id','version','is_top','inning','outs','bases_state',
    'swl_base_players','home_runs','away_runs','balls','strikes'])
 THEN RAISE EXCEPTION 'DP_UNDO_SNAPSHOT_INVALID'; END IF;
 prior:=jsonb_populate_record(NULL::public.swl_live_games,saved.prior);
 IF prior.id IS DISTINCT FROM g.id OR prior.version IS DISTINCT FROM e.version-1
 THEN RAISE EXCEPTION 'DP_UNDO_SNAPSHOT_INVALID'; END IF;
 team:=CASE WHEN prior.is_top THEN prior.away_team_id ELSE prior.home_team_id END;
 IF v_actor IS NULL OR g.status NOT IN ('IN_PROGRESS','FINAL')
 OR coalesce(g.swl_home_signed,false) OR coalesce(g.swl_away_signed,false)
 OR e.batting_team_id IS DISTINCT FROM team
 OR v_actor IS DISTINCT FROM (CASE WHEN prior.is_top THEN g.away_manager_id ELSE g.home_manager_id END)
 OR public.swl_can_manage_roster(team) IS DISTINCT FROM true THEN
   RAISE EXCEPTION 'DP_UNDO_NOT_ALLOWED' USING ERRCODE='42501';
 END IF;
 IF g.swl_knockout_pending IS NOT NULL
 THEN RAISE EXCEPTION 'KNOCKOUT_DECISION_PENDING'; END IF;
 SELECT * INTO credit FROM public.swl_v56_pitching_events
 WHERE game_id=g.id AND version=g.version FOR UPDATE;
 IF NOT FOUND OR credit.outs<>2 OR credit.pitcher_id::text IS DISTINCT FROM e.event_data->>'pitcher_id' THEN
   RAISE EXCEPTION 'PITCHING_STATS_MISMATCH';
 END IF;
 UPDATE public.swl_live_games SET
   inning=prior.inning,is_top=prior.is_top,status=prior.status,
   outs=prior.outs,balls=prior.balls,strikes=prior.strikes,
   bases_state=prior.bases_state,swl_base_players=prior.swl_base_players,
   swl_ghost_player=prior.swl_ghost_player,home_runs=prior.home_runs,away_runs=prior.away_runs,
   home_innings=prior.home_innings,away_innings=prior.away_innings,
   swl_finish_reason=prior.swl_finish_reason,
   swl_final_half_completed=prior.swl_final_half_completed,
   version=g.version+1,updated_at=now() WHERE id=g.id;
 DELETE FROM public.swl_v56_runner_identity WHERE game_id=g.id;
 IF saved.runner_identity IS NOT NULL THEN
   INSERT INTO public.swl_v56_runner_identity
   SELECT * FROM jsonb_populate_record(NULL::public.swl_v56_runner_identity,
     saved.runner_identity || jsonb_build_object('game_version',g.version+1));
 END IF;
 IF saved.cursor_before IS NULL THEN
   DELETE FROM public.swl_game_batting_turns WHERE game_id=g.id AND team_id=team;
 ELSE
   UPDATE public.swl_game_batting_turns SET next_order=saved.cursor_before,updated_at=now()
   WHERE game_id=g.id AND team_id=team;
 END IF;
 DELETE FROM public.swl_v56_pitching_events WHERE game_id=g.id AND version=g.version;
 INSERT INTO public.swl_game_events(game_id,actor_id,batting_team_id,inning,is_top,event_type,event_data,version)
 VALUES(g.id,v_actor,team,prior.inning,prior.is_top,'UNDO_OUT',
   jsonb_build_object('reverts_version',g.version,'previous_version',g.version,
    'reverts_type','DOUBLE_PLAY','pitching_credit',to_jsonb(credit)),g.version+1);
 RETURN jsonb_build_object('id',g.id,'version',g.version+1,'action','UNDO_OUT','outs',prior.outs);
END;
$function$;

-- LAB PostgreSQL 17.11 | swl_can_manage_roster(uuid) | md5(prosrc) 393e41b5296a23c32b922534d51c9162
CREATE OR REPLACE FUNCTION public.swl_can_manage_roster(p_team_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
      SELECT
          auth.uid() IS NOT NULL
              AND (
                    EXISTS (
                            SELECT 1
                                    FROM public.team_admins a
                                            WHERE a.team_id = p_team_id
                                                      AND a.user_id = auth.uid()
                                                                AND a.status = 'active'
                                                                          AND a.revoked_at IS NULL
                                                                                )
                                                                                      OR
                                                                                            EXISTS (
                                                                                                    SELECT 1
                                                                                                            FROM public.team_managers m
                                                                                                                    WHERE m.team_id = p_team_id
                                                                                                                              AND m.user_id = auth.uid()
                                                                                                                                        AND m.status = 'active'
                                                                                                                                                  AND m.starts_at <= now()
                                                                                                                                                            AND (
                                                                                                                                                                        m.expires_at IS NULL
                                                                                                                                                                                    OR m.expires_at > now()
                                                                                                                                                                                              )
                                                                                                                                                                                                    )
                                                                                                                                                                                                        );
                                                                                                                                                                                                        $function$;

-- LAB PostgreSQL 17.11 | swl_v53_substitute_batter(uuid,uuid,integer,uuid,uuid,bigint,bigint) | md5(prosrc) b840695c422d2427c78d19f81ddd64e8
CREATE OR REPLACE FUNCTION public.swl_v53_substitute_batter(p_game_id uuid, p_team_id uuid, p_batting_order integer, p_outgoing_id uuid, p_incoming_id uuid, p_expected_revision bigint, p_expected_game_version bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 g public.swl_live_games%rowtype; l public.swl_game_lineups%rowtype;
 uid uuid:=auth.uid(); n integer; slot jsonb; new_revision bigint; new_version bigint;
begin
 if uid is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 select * into g from public.swl_live_games where id=p_game_id for update;
 if not found then raise exception 'GAME_NOT_FOUND'; end if;
 if g.status in ('FINAL','OFFICIAL') then raise exception 'GAME_CLOSED'; end if;
 if g.version is distinct from p_expected_game_version then
   raise exception 'STALE_GAME_VERSION' using errcode='40001'; end if;
 if not ((p_team_id=g.home_team_id and uid=g.home_manager_id) or
         (p_team_id=g.away_team_id and uid=g.away_manager_id)) then
   raise exception 'NOT_TEAM_MANAGER' using errcode='42501'; end if;
 if not (exists(select 1 from public.team_admins where team_id=p_team_id and user_id=uid and status='active')
   or exists(select 1 from public.team_managers where team_id=p_team_id and user_id=uid
      and status='active' and starts_at<=now() and (expires_at is null or expires_at>now()))) then
   raise exception 'TEAM_PERMISSION_REVOKED' using errcode='42501'; end if;
 select * into l from public.swl_game_lineups where game_id=p_game_id and team_id=p_team_id for update;
 if not found then raise exception 'LINEUP_REQUIRED'; end if;
 if l.revision is distinct from p_expected_revision then
   raise exception 'STALE_LINEUP_REVISION' using errcode='40001'; end if;
 n:=jsonb_array_length(l.lineup);
 if p_batting_order not between 1 and n then raise exception 'INVALID_BATTING_SLOT'; end if;
 slot:=l.lineup->(p_batting_order-1);
 if (slot->>'player_id')::uuid is distinct from p_outgoing_id then
   raise exception 'OUTGOING_PLAYER_NOT_IN_SLOT'; end if;
 if p_incoming_id is null or p_incoming_id=p_outgoing_id then raise exception 'INVALID_INCOMING_PLAYER'; end if;
 if exists(select 1 from jsonb_array_elements(l.lineup) s where s->>'player_id'=p_incoming_id::text) then
   raise exception 'INCOMING_PLAYER_ALREADY_IN_LINEUP'; end if;
 if not exists(select 1 from public.rosters r where r.team_id=p_team_id
    and r.player_id=p_incoming_id and r.removed_at is null) then
   raise exception 'INCOMING_PLAYER_NOT_ON_ACTIVE_ROSTER'; end if;
 if exists(select 1 from public.swl_game_events e where e.game_id=p_game_id
    and e.batting_team_id=p_team_id and e.event_type='SUBSTITUTION'
    and e.event_data->>'outgoing_player_id'=p_incoming_id::text) then
   raise exception 'REENTRY_NOT_SUPPORTED'; end if;
 update public.swl_game_lineups set
    lineup=jsonb_set(l.lineup,array[(p_batting_order-1)::text,'player_id'],to_jsonb(p_incoming_id::text)),
    revision=revision+1,submitted_by=uid,updated_at=now()
 where game_id=p_game_id and team_id=p_team_id returning revision into new_revision;
 update public.swl_live_games set version=version+1,updated_at=now()
 where id=p_game_id returning version into new_version;
 insert into public.swl_game_events(game_id,actor_id,batting_team_id,inning,is_top,event_type,event_data,version)
 values(p_game_id,uid,p_team_id,g.inning,g.is_top,'SUBSTITUTION',
 jsonb_build_object('batting_order',p_batting_order,'outgoing_player_id',p_outgoing_id,
 'incoming_player_id',p_incoming_id,'lineup_revision',new_revision),new_version);
 return jsonb_build_object('game_id',p_game_id,'team_id',p_team_id,
 'batting_order',p_batting_order,'revision',new_revision,'version',new_version);
end $function$;

-- LAB PostgreSQL 17.11 | swl_v56_substitute_batter(uuid,uuid,integer,uuid,uuid,bigint,bigint) | md5(prosrc) 350e0543e5e80b9e7f2275c1768f978d
CREATE OR REPLACE FUNCTION public.swl_v56_substitute_batter(p_game_id uuid, p_team_id uuid, p_batting_order integer, p_outgoing_id uuid, p_incoming_id uuid, p_expected_revision bigint, p_expected_game_version bigint)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  g public.swl_live_games%rowtype;
  l public.swl_game_lineups%rowtype;
  position text;
  next_version bigint;
  actor uuid := auth.uid();
begin
  select * into g from public.swl_live_games where id = p_game_id for update;
  if not found or actor is null or p_team_id is null or
      ((g.home_team_id = p_team_id and g.home_manager_id = actor)
       or (g.away_team_id = p_team_id and g.away_manager_id = actor)) is not true
      or public.swl_can_manage_roster(p_team_id) is not true then
    raise exception using errcode = '42501', message = 'Solo puede sustituir el mánager de ese equipo.';
  end if;
  if g.status::text is distinct from 'IN_PROGRESS' or g.version is distinct from p_expected_game_version then
    raise exception 'El partido o su versión cambió.';
  end if;
  select * into l from public.swl_game_lineups
    where game_id = p_game_id and team_id = p_team_id for update;
  if not found then raise exception 'Alineación no disponible.'; end if;
  if l.pitcher_id = p_incoming_id then
    raise exception 'El pitcher de solo defensa no puede entrar por esta vía al orden al bate.';
  end if;
  perform public.swl_v53_substitute_batter(p_game_id => p_game_id, p_team_id => p_team_id,
    p_batting_order => p_batting_order, p_outgoing_id => p_outgoing_id, p_incoming_id => p_incoming_id,
    p_expected_revision => p_expected_revision, p_expected_game_version => p_expected_game_version);
  select version into next_version from public.swl_live_games where id = p_game_id;
  if next_version is distinct from g.version + 1 then
    raise exception 'La sustitución no generó la versión esperada.';
  end if;
  perform public.swl_v56_validate_base_players(public.swl_v56_base_occupancy(g.bases_state),g.swl_base_players);
  if exists (select 1 from public.swl_live_games latest where latest.id = g.id
      and (latest.bases_state is distinct from g.bases_state or latest.inning is distinct from g.inning
           or latest.is_top is distinct from g.is_top)) then
    raise exception 'La sustitución no puede cambiar bases ni media entrada.';
  end if;
  position := l.defensive_positions ->> p_outgoing_id::text;
  update public.swl_game_lineups set
    defensive_positions = (l.defensive_positions - p_outgoing_id::text)
      || case when position is null then '{}'::jsonb else jsonb_build_object(p_incoming_id::text, position) end,
    pitcher_id = case when l.pitcher_id = p_outgoing_id then p_incoming_id else l.pitcher_id end,
    designated_hitter_id = case when l.designated_hitter_id = p_outgoing_id then p_incoming_id else l.designated_hitter_id end
  where game_id = p_game_id and team_id = p_team_id;
  if p_incoming_id = any(g.swl_base_players) then
    raise exception 'El sustituto ya figura en una base.';
  end if;
  if p_outgoing_id = any(g.swl_base_players) then
    update public.swl_live_games set
      swl_base_players = array_replace(g.swl_base_players,p_outgoing_id,p_incoming_id),
      swl_ghost_player = case when g.swl_ghost_player = p_outgoing_id
        then p_incoming_id else g.swl_ghost_player end
      where id = g.id;
  end if;
  if l.pitcher_id = p_outgoing_id then
    insert into public.swl_v56_pitcher_changes(game_id,team_id,version,old_pitcher_id,new_pitcher_id,innings_number,actor_id)
      values (p_game_id, p_team_id, next_version, p_outgoing_id, p_incoming_id, g.inning, actor);
  end if;
end;
$function$;

-- LAB PostgreSQL 17.11 | swl_v56_change_pitcher(uuid,bigint,uuid,uuid) | md5(prosrc) 34445d8774a9218987ec74372f8a7c8c
CREATE OR REPLACE FUNCTION public.swl_v56_change_pitcher(p_game_id uuid, p_expected_version bigint, p_team_id uuid, p_player_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  g public.swl_live_games%rowtype;
  l public.swl_game_lineups%rowtype;
  actor uuid := auth.uid();
  previous_position text;
  current_pitcher_position text;
  candidate_in_order boolean;
  current_pitcher_in_order boolean;
begin
  select * into g from public.swl_live_games where id = p_game_id for update;
  if not found or actor is null or g.is_top is null or p_team_id is null
      or (case when g.is_top then g.home_team_id else g.away_team_id end) is distinct from p_team_id
      or (case when g.is_top then g.home_manager_id else g.away_manager_id end) is distinct from actor
      or public.swl_can_manage_roster(p_team_id) is not true then
    raise exception using errcode = '42501', message = 'Cambio reservado al mánager del equipo a la defensa.';
  end if;
  if g.status::text is distinct from 'IN_PROGRESS' or g.version is distinct from p_expected_version
      or g.balls is distinct from 0 or g.strikes is distinct from 0 then
    raise exception 'Cambia el pitcher entre bateadores, con la versión actual del marcador.';
  end if;
  select * into l from public.swl_game_lineups
    where game_id = p_game_id and team_id = p_team_id for update;
  if not found or l.pitcher_id is null or l.pitcher_id = p_player_id
      or not exists (select 1 from public.rosters where team_id = p_team_id
                    and player_id = p_player_id and removed_at is null) then
    raise exception 'El nuevo pitcher debe pertenecer al roster activo y ser distinto del actual.';
  end if;
  previous_position := l.defensive_positions ->> p_player_id::text;
  current_pitcher_position := l.defensive_positions ->> l.pitcher_id::text;
  if current_pitcher_position is distinct from 'P' then
    raise exception 'La defensa actual no identifica al pitcher en P.';
  end if;
  select exists(select 1 from jsonb_array_elements(l.lineup) s
                where s ->> 'player_id' = p_player_id::text) into candidate_in_order;
  select exists(select 1 from jsonb_array_elements(l.lineup) s
                where s ->> 'player_id' = l.pitcher_id::text) into current_pitcher_in_order;
  if current_pitcher_in_order is distinct from l.pitcher_bats
      or candidate_in_order is distinct from l.pitcher_bats
      or (l.pitcher_bats and previous_position is null)
      or (not l.pitcher_bats and previous_position is not null)
      or previous_position = 'P'
      or p_player_id = l.designated_hitter_id then
    raise exception 'El cambio de pitcher debe preservar el orden de bateo y el DH.';
  end if;
  if exists (
    select 1
    from public.swl_game_lineups rival
    where rival.game_id = p_game_id and rival.team_id <> p_team_id
      and (p_player_id in (rival.pitcher_id, rival.designated_hitter_id)
        or rival.defensive_positions ? p_player_id::text
        or exists (
          select 1 from jsonb_array_elements(rival.lineup) as slot(item)
          where slot.item->>'player_id' = p_player_id::text
        ))
  ) then
    raise exception 'PELOTERO_EN_AMBOS_EQUIPOS';
  end if;

  if exists (
    select 1 from public.swl_game_events e
    where e.game_id=p_game_id and e.batting_team_id=p_team_id
      and e.event_type='SUBSTITUTION' and e.event_data->>'outgoing_player_id'=p_player_id::text
  ) then
    raise exception 'REENTRY_NOT_SUPPORTED';
  end if;
  update public.swl_game_lineups
    set pitcher_id = p_player_id, revision = l.revision + 1, updated_at = now(),
        defensive_positions = (l.defensive_positions - l.pitcher_id::text)
          || jsonb_build_object(p_player_id::text, 'P')
          || case when previous_position is not null
               then jsonb_build_object(l.pitcher_id::text, previous_position)
               else '{}'::jsonb end
    where game_id = p_game_id and team_id = p_team_id;
  insert into public.swl_v56_pitcher_changes
    (game_id, team_id, version, old_pitcher_id, new_pitcher_id, innings_number, actor_id)
    values (p_game_id, p_team_id, g.version + 1, l.pitcher_id, p_player_id, g.inning, actor);
  update public.swl_live_games set version = g.version + 1 where id = p_game_id;
end;
$function$;

-- LAB PostgreSQL 17.11 | swl_v57_double_play_advanced(uuid,bigint,integer,jsonb,text) | md5(prosrc) 7de5a1efe79242ad3c065c7da7fb7c32
CREATE OR REPLACE FUNCTION public.swl_v57_double_play_advanced(p_game_id uuid, p_expected_version bigint, p_source integer, p_advances jsonb, p_third_out text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$

DECLARE g public.swl_live_games%ROWTYPE; team uuid; lineup jsonb; turn_number integer; batter uuid; runner uuid; new_outs integer; new_inning integer; new_top boolean; pitcher uuid; occupied boolean[]; i integer; dest integer; previous integer:=4; normalized integer;
 moved uuid[]:=array[null,null,null]::uuid[]; scorers uuid[]:=array[]::uuid[]; runs integer; half_ended boolean;
BEGIN
 IF p_source IS NULL OR p_source NOT BETWEEN 1 AND 3 THEN RAISE EXCEPTION 'INVALID_RUNNER_SOURCE'; END IF;
 g:=public.swl_v56_lock_batting_turn(p_game_id,p_expected_version);
 IF g.outs>1 THEN RAISE EXCEPTION 'DOUBLE_PLAY_REQUIRES_FEWER_THAN_TWO_OUTS'; END IF;
 occupied:=public.swl_v56_base_occupancy(g.bases_state);
 IF occupied[p_source] IS DISTINCT FROM true THEN RAISE EXCEPTION 'RUNNER_NOT_ON_BASE'; END IF;

 PERFORM public.swl_v56_validate_base_players(occupied,g.swl_base_players);
 runner:=g.swl_base_players[p_source];
 team:=CASE WHEN g.is_top THEN g.away_team_id ELSE g.home_team_id END;
 SELECT l.lineup INTO lineup FROM public.swl_game_lineups l WHERE l.game_id=g.id AND l.team_id=team;
 IF lineup IS NULL OR jsonb_typeof(lineup)<>'array' OR jsonb_array_length(lineup) NOT BETWEEN 9 AND 13 THEN RAISE EXCEPTION 'LINEUP_REQUIRED'; END IF;
 SELECT next_order INTO turn_number FROM public.swl_game_batting_turns WHERE game_id=g.id AND team_id=team FOR UPDATE;
 turn_number:=coalesce(turn_number,1);
 IF turn_number NOT BETWEEN 1 AND jsonb_array_length(lineup) THEN RAISE EXCEPTION 'INVALID_BATTING_TURN'; END IF;
 batter:=(lineup->(turn_number-1)->>'player_id')::uuid;
 IF batter IS NULL OR batter=ANY(g.swl_base_players) THEN RAISE EXCEPTION 'INVALID_BATTER'; END IF;
 IF jsonb_typeof(p_advances) IS DISTINCT FROM 'object' THEN
   RAISE EXCEPTION 'INVALID_DOUBLE_PLAY_ADVANCES';
 END IF;
 IF EXISTS (SELECT 1 FROM jsonb_each(p_advances) kv WHERE kv.key NOT IN ('1','2','3')
     OR jsonb_typeof(kv.value)<>'number' OR kv.value::text !~ '^[0-3]$')
 OR p_third_out IS NULL OR p_third_out NOT IN ('FORCE','TIME') THEN
   RAISE EXCEPTION 'INVALID_DOUBLE_PLAY_ADVANCES';
 END IF;
 half_ended:=g.outs=1;
 FOR i IN REVERSE 3..1 LOOP
   dest:=(p_advances->>i::text)::integer;
   IF NOT occupied[i] OR i=p_source THEN
     IF dest IS NOT NULL THEN RAISE EXCEPTION 'INVALID_RUNNER_SOURCE'; END IF;
     CONTINUE;
   END IF;
   IF dest IS NULL THEN dest:=i; END IF;
   normalized:=CASE WHEN dest=0 THEN 4 ELSE dest END;
   IF normalized<i OR normalized>previous OR (normalized=previous AND normalized<>4) THEN
     RAISE EXCEPTION 'INVALID_DOUBLE_PLAY_ADVANCE_ORDER';
   END IF;
   previous:=normalized;
   IF dest=0 THEN
     IF half_ended AND (p_third_out<>'TIME' OR i<p_source) THEN
       RAISE EXCEPTION 'DOUBLE_PLAY_RUN_CANNOT_SCORE_ON_THIRD_OUT';
     END IF;
     scorers:=array_append(scorers,g.swl_base_players[i]);
   ELSE
     moved[dest]:=g.swl_base_players[i];
   END IF;
 END LOOP;
 runs:=cardinality(scorers);
 IF half_ended THEN moved:=array[null,null,null]::uuid[]; END IF;
 new_outs:=g.outs+2;new_top:=g.is_top;new_inning:=g.inning;
 IF new_outs=3 THEN
   new_outs:=0;
   IF g.is_top THEN new_top:=false; ELSE new_top:=true;new_inning:=g.inning+1; END IF;
 END IF;
 INSERT INTO swl_private.v57_dp_undo_state(game_id,version,prior,cursor_before,runner_identity,snapshot_schema)
 VALUES(g.id,g.version+1,to_jsonb(g),(SELECT next_order FROM public.swl_game_batting_turns WHERE game_id=g.id AND team_id=team),
   (SELECT to_jsonb(r) FROM public.swl_v56_runner_identity r WHERE r.game_id=g.id),2);
 UPDATE public.swl_live_games SET outs=new_outs,balls=0,strikes=0,inning=new_inning,is_top=new_top,
 bases_state=jsonb_build_object('first',moved[1] is not null,'second',moved[2] is not null,'third',moved[3] is not null),
 swl_base_players=moved,swl_ghost_player=CASE WHEN g.swl_ghost_player=ANY(moved) THEN g.swl_ghost_player END,
 away_runs=g.away_runs+CASE WHEN g.is_top THEN runs ELSE 0 END,
 home_runs=g.home_runs+CASE WHEN g.is_top THEN 0 ELSE runs END,
 away_innings=CASE WHEN g.is_top THEN public.swl_v56_add_inning_runs(g.away_innings,g.inning,runs) ELSE g.away_innings END,
 home_innings=CASE WHEN g.is_top THEN g.home_innings ELSE public.swl_v56_add_inning_runs(g.home_innings,g.inning,runs) END,
 version=g.version+1,updated_at=now() WHERE id=g.id;
 INSERT INTO public.swl_game_batting_turns(game_id,team_id,next_order,updated_at)
 VALUES(g.id,team,turn_number%jsonb_array_length(lineup)+1,now())
 ON CONFLICT(game_id,team_id) DO UPDATE SET next_order=excluded.next_order,updated_at=excluded.updated_at;
 SELECT pitcher_id INTO pitcher FROM public.swl_game_lineups WHERE game_id=g.id AND team_id=(CASE WHEN g.is_top THEN g.home_team_id ELSE g.away_team_id END);
 INSERT INTO public.swl_game_events(game_id,actor_id,batting_team_id,inning,is_top,event_type,event_data,version)
 VALUES(g.id,auth.uid(),team,g.inning,g.is_top,'DOUBLE_PLAY',
 jsonb_build_object('scope','double_play','pitcher_id',pitcher,'previous_version',g.version,'batter_id',batter,'runner_id',runner,
 'source',p_source,'outs_added',2,'batting_order',turn_number,'runs',runs,'rbi',0,'advances',p_advances,
 'third_out_type',case when half_ended then p_third_out end,'scoring_player_ids',to_jsonb(scorers),
 'plate_appearance_completed',true,'ab',1),g.version+1);

 IF pitcher IS NULL THEN RAISE EXCEPTION 'PITCHER_REQUIRED'; END IF;
 PERFORM public.swl_v56_accumulate_pitching(g,pitcher,'OUT');
 PERFORM public.swl_v56_close_after_play(g);
 RETURN jsonb_build_object('id',g.id,'version',g.version+1,'action','DOUBLE_PLAY','outs_added',2,'half_ended',g.outs=1);
END;
$function$;

-- LAB PostgreSQL 17.11 | swl_v57_batted_ball(uuid,bigint,text,uuid,jsonb) | md5(prosrc) fb53a0e9f8139ae4ec5ab30ca519a377
CREATE OR REPLACE FUNCTION public.swl_v57_batted_ball(p_game_id uuid, p_expected_version bigint, p_action text, p_batter_id uuid, p_data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
 g public.swl_live_games%ROWTYPE; lineup jsonb; team uuid; pitcher uuid; batting_order integer;
 bbase integer; moves integer[]:=ARRAY[NULL,NULL,NULL]::integer[]; occ boolean[]; players uuid[];
 new_players uuid[]:=ARRAY[NULL,NULL,NULL]::uuid[]; new_occ boolean[]:=ARRAY[false,false,false];
 i integer; d integer; target integer; last_target integer; outs_made integer:=0; scored integer:=0;
 scoring_players uuid[]:=ARRAY[]::uuid[];
 terminal boolean:=false; retired_source integer; forced_out boolean:=false; confirmed_timing boolean:=false;
 new_bases jsonb; new_innings jsonb; new_home integer; new_away integer; result jsonb;
BEGIN
 IF p_action IS DISTINCT FROM 'HIT_WITH_OUT' OR p_data IS NULL OR jsonb_typeof(p_data)<>'object' THEN
   RAISE EXCEPTION 'V57_COMPLEX_PLAY_NOT_ENABLED'; END IF;
 IF p_batter_id IS NULL OR p_data->>'p_batter_id' IS DISTINCT FROM p_batter_id::text THEN
   RAISE EXCEPTION 'BATTER_ID_MISMATCH'; END IF;
 IF p_data->>'p_batter_base' !~ '^[1-4]$' THEN RAISE EXCEPTION 'INVALID_BATTER_BASE'; END IF;
 bbase:=(p_data->>'p_batter_base')::integer;
 FOR i IN 1..3 LOOP
   IF p_data->(ARRAY['p_first_to','p_second_to','p_third_to'])[i] IS NOT NULL
      AND p_data->>(ARRAY['p_first_to','p_second_to','p_third_to'])[i] IS NOT NULL THEN
      IF p_data->>(ARRAY['p_first_to','p_second_to','p_third_to'])[i] !~ '^-?[0-9]+$' THEN
        RAISE EXCEPTION 'INVALID_RUNNER_DESTINATION'; END IF;
      moves[i]:=(p_data->>(ARRAY['p_first_to','p_second_to','p_third_to'])[i])::integer;
   END IF;
 END LOOP;
 IF p_data ? 'count_runs_on_third_out' AND jsonb_typeof(p_data->'count_runs_on_third_out') <> 'boolean' THEN
   RAISE EXCEPTION 'INVALID_TIMING_CONFIRMATION'; END IF;
 IF p_data ? 'p_last_out_source' AND p_data->'p_last_out_source' IS DISTINCT FROM 'null'::jsonb
 THEN RAISE EXCEPTION 'V57_COMPLEX_PLAY_NOT_ENABLED'; END IF;
 confirmed_timing:=coalesce((p_data->>'count_runs_on_third_out')::boolean,false);
 outs_made:=(SELECT count(*) FROM unnest(moves) x WHERE x<0);
 IF outs_made=0 THEN
   RETURN public.swl_v56_apply_hit(p_game_id,p_expected_version,p_batter_id,bbase,moves[1],moves[2],moves[3]);
 END IF;
 IF outs_made<>1 OR bbase=4 THEN RAISE EXCEPTION 'V57_COMPLEX_PLAY_NOT_ENABLED'; END IF;
 g:=public.swl_v56_lock_batting_turn(p_game_id,p_expected_version);
 terminal := g.outs=2;
 team:=CASE WHEN g.is_top THEN g.away_team_id ELSE g.home_team_id END;
 SELECT l.lineup INTO lineup FROM public.swl_game_lineups l WHERE l.game_id=g.id AND l.team_id=team;
 IF lineup IS NULL OR jsonb_typeof(lineup)<>'array' OR jsonb_array_length(lineup) NOT BETWEEN 9 AND 13 THEN
 RAISE EXCEPTION 'LINEUP_REQUIRED'; END IF;
 SELECT next_order INTO batting_order FROM public.swl_game_batting_turns WHERE game_id=g.id AND team_id=team FOR UPDATE;
 IF batting_order IS NULL OR batting_order NOT BETWEEN 1 AND jsonb_array_length(lineup)
 OR lineup->(batting_order-1)->>'player_id' IS DISTINCT FROM p_batter_id::text THEN
 RAISE EXCEPTION 'WRONG_BATTER_TURN'; END IF;
 occ:=public.swl_v56_base_occupancy(g.bases_state);
 players:=g.swl_base_players;
 PERFORM public.swl_v56_validate_base_players(occ,players);
 IF p_batter_id=ANY(players) THEN RAISE EXCEPTION 'BATTER_ALREADY_ON_BASE'; END IF;
 last_target:=bbase;
 FOR i IN 1..3 LOOP
   d:=moves[i];
   IF occ[i] IS DISTINCT FROM (d IS NOT NULL) THEN RAISE EXCEPTION 'RUNNER_DESTINATIONS_REQUIRED'; END IF;
   IF d IS NOT NULL THEN
     IF (i=1 AND d NOT IN (0,2,3,-2,-3,-4))
     OR (i=2 AND d NOT IN (0,3,-3,-4))
     OR (i=3 AND d NOT IN (0,-4)) THEN RAISE EXCEPTION 'INVALID_RUNNER_DESTINATION'; END IF;
     IF d<0 THEN
       retired_source:=i;
       IF -d<=i THEN RAISE EXCEPTION 'INVALID_OUT_BASE'; END IF;
     ELSE
       target:=CASE WHEN d=0 THEN 4 ELSE d END;
       IF target<last_target OR (target=last_target AND target<>4) THEN
         RAISE EXCEPTION 'RUNNER_ORDER_INVALID'; END IF;
       last_target:=target;
       IF d=0 THEN
         scored:=scored+1;
         scoring_players:=array_append(scoring_players,players[i]);
       ELSE
         IF new_occ[d] THEN RAISE EXCEPTION 'DUPLICATE_OCCUPIED_BASE'; END IF;
         new_occ[d]:=true;new_players[d]:=players[i];
       END IF;
     END IF;
   END IF;
 END LOOP;
 IF new_occ[bbase] THEN RAISE EXCEPTION 'BATTER_BASE_OCCUPIED'; END IF;
 new_occ[bbase]:=true;new_players[bbase]:=p_batter_id;
 IF terminal THEN
   forced_out := moves[retired_source] = -(retired_source+1)
     AND (retired_source=1 OR (occ[1] AND (retired_source=2 OR occ[2])));
   scored:=0;
   scoring_players:=ARRAY[]::uuid[];
   IF confirmed_timing AND NOT forced_out THEN
     FOR i IN (retired_source+1)..3 LOOP
       IF moves[i]=0 THEN
         scored:=scored+1;
         scoring_players:=array_append(scoring_players,players[i]);
       END IF;
     END LOOP;
   END IF;
   new_occ:=ARRAY[false,false,false];
   new_players:=ARRAY[null,null,null]::uuid[];
 END IF;
 new_bases:=jsonb_build_object('first',new_occ[1],'second',new_occ[2],'third',new_occ[3]);
 PERFORM public.swl_v56_validate_base_players(new_occ,new_players);
 new_home:=g.home_runs+(CASE WHEN g.is_top THEN 0 ELSE scored END);
 new_away:=g.away_runs+(CASE WHEN g.is_top THEN scored ELSE 0 END);
 IF scored>0 THEN
   result:=public.swl_v53_inning_delta(g.home_innings,g.away_innings,g.inning,g.is_top,g.home_runs,g.away_runs,new_home,new_away);
 ELSE
   result:=jsonb_build_object('home_innings',g.home_innings,'away_innings',g.away_innings);
 END IF;
 SELECT pitcher_id INTO pitcher FROM public.swl_game_lineups WHERE game_id=g.id AND team_id=
   (CASE WHEN g.is_top THEN g.home_team_id ELSE g.away_team_id END);
 UPDATE public.swl_live_games SET
  outs=CASE WHEN terminal THEN 0 ELSE g.outs+1 END,
  inning=g.inning+CASE WHEN terminal AND NOT g.is_top THEN 1 ELSE 0 END,
  is_top=CASE WHEN terminal THEN NOT g.is_top ELSE g.is_top END,
  balls=0,strikes=0,
  home_runs=new_home,away_runs=new_away,
  home_hits=g.home_hits+(CASE WHEN g.is_top THEN 0 ELSE 1 END),
  away_hits=g.away_hits+(CASE WHEN g.is_top THEN 1 ELSE 0 END),
  home_innings=result->'home_innings',away_innings=result->'away_innings',
  bases_state=new_bases,version=g.version+1,updated_at=now()
 WHERE id=g.id;
 UPDATE public.swl_live_games SET swl_base_players=new_players,
  swl_ghost_player=CASE WHEN g.swl_ghost_player=ANY(new_players) THEN g.swl_ghost_player END WHERE id=g.id;
 UPDATE public.swl_game_batting_turns SET
  next_order=CASE WHEN batting_order=jsonb_array_length(lineup) THEN 1 ELSE batting_order+1 END,
  updated_at=now() WHERE game_id=g.id AND team_id=team;
 INSERT INTO public.swl_game_events(game_id,actor_id,batting_team_id,inning,is_top,event_type,event_data,version)
 VALUES(g.id,(SELECT auth.uid()),team,g.inning,g.is_top,'HIT',
 jsonb_build_object('scope','hit_with_runner_out','previous_version',g.version,'batter_id',p_batter_id,
 'batting_order',batting_order,'batter_base',bbase,'first_to',moves[1],'second_to',moves[2],
 'third_to',moves[3],'outs_added',1,'runs',scored,'scoring_player_ids',to_jsonb(scoring_players),'rbi',scored,
 'third_out',terminal,'out_at_base',-moves[retired_source],
 'out_runner_id',players[(SELECT x.i FROM unnest(moves) WITH ORDINALITY AS x(destination,i) WHERE x.destination<0 LIMIT 1)]::text),g.version+1);
 PERFORM public.swl_v56_accumulate_pitching(g,pitcher,'HIT');
 PERFORM public.swl_v56_close_after_play(g);
 RETURN jsonb_build_object('id',g.id,'version',g.version+1,'action','HIT','runs',scored,'outs_added',1,'third_out',terminal,'bases',new_bases);
END $function$;
