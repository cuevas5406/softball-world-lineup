-- Ejecutar únicamente en el ensayo sintético autorizado.
CREATE TEMP VIEW swl_v59_integrity AS
SELECT jsonb_build_object(
  'players', (SELECT coalesce(jsonb_agg(to_jsonb(p) ORDER BY p.id), '[]') FROM public.players p),
  'teams', (SELECT coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.id), '[]') FROM public.teams t),
  'games', (SELECT coalesce(jsonb_agg(to_jsonb(g) ORDER BY g.id), '[]') FROM public.swl_live_games g),
  'events', (SELECT coalesce(jsonb_agg(to_jsonb(e) ORDER BY e.id), '[]') FROM public.swl_game_events e),
  'lineups', (SELECT coalesce(jsonb_agg(to_jsonb(l) ORDER BY l.game_id, l.team_id), '[]')
    FROM public.swl_game_lineups l),
  'pitches', (SELECT coalesce(jsonb_agg(to_jsonb(p) ORDER BY to_jsonb(p)::text), '[]')
    FROM public.swl_v56_pitching_events p),
  'pitcher_changes', (SELECT coalesce(jsonb_agg(to_jsonb(c) ORDER BY to_jsonb(c)::text), '[]')
    FROM public.swl_v56_pitcher_changes c),
  'sequences', (SELECT coalesce(jsonb_agg(to_jsonb(s) ORDER BY s.schemaname, s.sequencename), '[]')
    FROM pg_sequences s WHERE s.schemaname IN ('public', 'swl_private')),
  'identities', (SELECT coalesce(jsonb_agg(to_jsonb(i) ORDER BY i.player_id), '[]')
    FROM swl_private.player_identity i),
  'users', (SELECT coalesce(jsonb_agg(to_jsonb(u) ORDER BY u.id), '[]') FROM auth.users u),
  'box_source', (SELECT jsonb_build_array(pg_get_functiondef(p.oid), p.proowner, p.proacl::text)
    FROM pg_proc p WHERE p.oid = 'public.swl_v57_spectator_box_source(uuid)'::regprocedure)
) AS snapshot;
CREATE TEMP TABLE swl_v59_integrity_before AS SELECT * FROM swl_v59_integrity;
