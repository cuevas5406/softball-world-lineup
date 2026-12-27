\set ON_ERROR_STOP on
\ir ensayo_fuente_bateo.sql
\ir fuente_bateo.sql
\ir puntaje_bateo.sql

INSERT INTO public.players VALUES ('00000000-0000-0000-0000-000000000006','Pelotero','F');
INSERT INTO swl_private.v59_fan_adult_authorization(player_id)
VALUES ('00000000-0000-0000-0000-000000000006');

INSERT INTO public.swl_live_games
SELECT ('40000000-0000-0000-0000-00000000000' || n)::uuid, 'OFFICIAL',
       ((date_trunc('year', now() AT TIME ZONE 'America/Santo_Domingo') -
         interval '10 months') AT TIME ZONE 'America/Santo_Domingo'),
       100, '20000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000002',2,0
FROM generate_series(1,3) n;

INSERT INTO public.swl_game_events
SELECT g.id, p.player_no * 10 + turn.n, g.home_team_id,
       CASE WHEN turn.n = 1 OR (turn.n = 2 AND p.player_no <= 2) THEN 'HIT' ELSE 'OUT' END,
       jsonb_build_object('batter_id', p.player_id, 'batter_base',
         CASE WHEN turn.n = 1 AND p.player_no <= 2 THEN 4 ELSE 1 END) ||
       CASE WHEN turn.n = 1 AND p.player_no <= 2 THEN
              jsonb_build_object('rbi',1,'scoring_player_ids',jsonb_build_array(p.player_id))
            WHEN turn.n = 1 AND p.player_no = 3 THEN '{}'::jsonb
            ELSE '{"rbi":0,"runs":0}'::jsonb END
FROM public.swl_live_games g
CROSS JOIN generate_series(1,3) turn(n)
CROSS JOIN LATERAL (
  SELECT players.id AS player_id, right(players.id::text,1)::integer AS player_no
  FROM public.players
  WHERE right(players.id::text,1) IN ('1','2','3','6')
) p
WHERE g.id::text LIKE '40000000-%';

DO $verify$
DECLARE
  march date := (date_trunc('year', now() AT TIME ZONE 'America/Santo_Domingo') -
                 interval '10 months')::date;
  signature text := 'swl_private.v59_award_batting_scores(date,text,text,text)';
  places bigint[];
  scores numeric[];
  pending bigint;
BEGIN
  SELECT array_agg(s.place ORDER BY s.place),array_agg(s.score ORDER BY s.place)
  INTO places,scores
  FROM swl_private.v59_award_batting_scores(march,'MONTH','Santo Domingo','Santo Domingo Oeste') s
  WHERE s.coverage='COMPLETE';
  SELECT count(*) INTO pending
  FROM swl_private.v59_award_batting_scores(march,'MONTH') s
  WHERE s.coverage='STATS_PENDING' AND s.place IS NULL AND s.score IS NULL AND s.rbi_per_appearance IS NULL;
  IF places IS DISTINCT FROM ARRAY[1,1,3]::bigint[]
     OR scores IS DISTINCT FROM ARRAY[75,75,0]::numeric[]
     OR pending <> 1
     OR has_function_privilege('authenticated',signature,'EXECUTE')
     OR has_function_privilege('anon',signature,'EXECUTE')
     OR has_function_privilege('service_role',signature,'EXECUTE')
  THEN
    RAISE EXCEPTION 'SWL_AWARD_BATTING_SCORE_OR_COVERAGE: %, %, %',places,scores,pending;
  END IF;
END $verify$;

\ir reversion_puntaje_bateo.sql
DO $verify$
BEGIN
  IF to_regprocedure('swl_private.v59_award_batting_scores(date,text,text,text)') IS NOT NULL
     OR to_regprocedure('swl_private.v59_award_batting_credits(date,text,text,text)') IS NULL
  THEN RAISE EXCEPTION 'SWL_AWARD_BATTING_SCORE_REVERSION'; END IF;
END $verify$;
\ir reversion_fuente_bateo.sql
