-- Synthetic historical game without recorded individual credits.
INSERT INTO public.teams(id,name) VALUES
  ('91000000-0000-0000-0000-000000000001','Local histórico'),
  ('91000000-0000-0000-0000-000000000002','Visitante histórico');
INSERT INTO public.swl_live_games(
  id,game_pin,status,created_at,version,inning,is_top,swl_regulation_innings,
  home_team_id,away_team_id,home_runs,away_runs,home_hits,away_hits,
  home_errors,away_errors,home_innings,away_innings,bases_state)
VALUES ('91000000-0000-0000-0000-000000000003','SWL-910003','OFFICIAL',
  '2024-01-01T00:00:00Z',1,6,false,6,
  '91000000-0000-0000-0000-000000000001','91000000-0000-0000-0000-000000000002',
  1,0,0,0,0,1,'[1]','[0]','{"first":false,"second":false,"third":false}');
INSERT INTO public.swl_game_events(id,game_id,version,batting_team_id,inning,is_top,event_type,event_data)
VALUES (910003,'91000000-0000-0000-0000-000000000003',1,
  '91000000-0000-0000-0000-000000000001',1,false,'ERROR','{"runs":1}');
