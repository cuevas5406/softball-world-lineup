-- SOLO entorno aislado con fixtures y funciones instaladas dentro del ensayo.
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000099',true);
INSERT INTO public.swl_live_games
SELECT ('00000000-0000-0000-0000-00000000004'||n)::uuid,
 '2026-11-01'::timestamptz,'00000000-0000-0000-0000-000000000011',
 '00000000-0000-0000-0000-000000000012',1,'OFFICIAL',true,false
FROM generate_series(1,6) n;
INSERT INTO public.swl_game_lineups
SELECT id,'00000000-0000-0000-0000-000000000001','{}','[]'
FROM public.swl_live_games WHERE status='OFFICIAL';
DO $test$
DECLARE
 g uuid := '00000000-0000-0000-0000-000000000021';
 p uuid := '00000000-0000-0000-0000-000000000001';
 first_page jsonb;
 second_page jsonb;
BEGIN
 IF (SELECT count(*) FROM public.swl_v58_confirmed_schedule()) <> 1
 THEN RAISE EXCEPTION 'SCHEDULE_FILTER_FAILED'; END IF;
 IF public.swl_v58_runner_card(g,7,1)->>'player_id' IS DISTINCT FROM p::text
 THEN RAISE EXCEPTION 'RUNNER_ID_FAILED'; END IF;
 IF public.swl_v58_runner_card(g,6,1) IS NOT NULL
 OR public.swl_v58_runner_card(g,7,2) IS NOT NULL
 OR public.swl_v58_runner_card(g,7,4) IS NOT NULL
 THEN RAISE EXCEPTION 'RUNNER_GUARD_FAILED'; END IF;
 first_page := public.swl_v58_public_player_stats_page(p);
 IF jsonb_array_length(first_page->'games') <> 5
 OR first_page->>'next' IS NULL
 THEN RAISE EXCEPTION 'FIRST_PAGE_FAILED'; END IF;
 second_page := public.swl_v58_public_player_stats_page(p,
 (first_page->'next'->>'date')::timestamptz,
 (first_page->'next'->>'id')::uuid);
 IF jsonb_array_length(second_page->'games') <> 1
 OR second_page->>'next' IS NOT NULL
 THEN RAISE EXCEPTION 'SECOND_PAGE_FAILED'; END IF;
 IF EXISTS (SELECT FROM jsonb_array_elements(first_page->'games') a
 CROSS JOIN jsonb_array_elements(second_page->'games') b
 WHERE a->'game'->>'id'=b->'game'->>'id')
 THEN RAISE EXCEPTION 'DUPLICATE_PAGE'; END IF;
 IF jsonb_array_length(public.swl_v58_public_player_stats_page(p,
 p_from=>'2027-01-01'::timestamptz)->'games') <> 0
 THEN RAISE EXCEPTION 'PERIOD_FILTER_FAILED'; END IF;
END;
$test$;
