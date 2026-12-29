BEGIN;
SET LOCAL lock_timeout='5s';
DO $$ BEGIN
 IF EXISTS(SELECT FROM swl_private.v59_ranking_team_sectors) THEN
 RAISE EXCEPTION 'SWL_REVERSAL_REQUIRES_SECTOR_BACKUP';
 END IF;
END $$;

-- cierre_v59_hit_out_tercera/reversion.sql
SET LOCAL lock_timeout='5s';
DO $guard$
DECLARE target regprocedure:=to_regprocedure('public.swl_v57_batted_ball(uuid,bigint,text,uuid,jsonb)');
  body text; definition text; old_acl aclitem[]; old_owner oid; old_conf text[];
BEGIN
 SELECT prosrc,proacl,proowner,proconfig INTO body,old_acl,old_owner,old_conf FROM pg_proc WHERE oid=target;
 IF md5(body) IS DISTINCT FROM 'cbf1321a26d5a81418eb635a1878d0ed' THEN
   RAISE EXCEPTION 'SWL_HIT_OUT_DEPENDENCY_CHANGED'; END IF;
 definition:=pg_get_functiondef(target);
 EXECUTE replace(definition,'d NOT IN (0,3,-4)','d NOT IN (0,-4)');
 IF NOT EXISTS(SELECT FROM pg_proc WHERE oid=target AND md5(prosrc)='86e9921f80b7b718cbe17a3daecf3605'
   AND proacl IS NOT DISTINCT FROM old_acl AND proowner=old_owner
   AND proconfig IS NOT DISTINCT FROM old_conf AND prosecdef) THEN
   RAISE EXCEPTION 'SWL_HIT_OUT_CONTRACT_CHANGED'; END IF;
END $guard$;

-- cierre_v59_doble_avisos/reversion.sql
DROP TRIGGER swl_v59_double_ready_accept ON public.swl_v56_challenges;
DROP TRIGGER swl_v59_double_ready_game ON public.swl_live_games;
DROP FUNCTION swl_private.v59_double_ready_accept();
DROP FUNCTION swl_private.v59_double_ready_game();
DROP FUNCTION swl_private.v59_double_ready_emit(uuid);

-- ranking_dinamico_v59/reversion_pitcheo.sql
DROP FUNCTION public.swl_v59_live_pitching_page(date,text,text,text,timestamptz,uuid,text,text);

-- ranking_dinamico_v59/reversion.sql
DROP FUNCTION public.swl_v59_live_batting_top(date,text,text,text,integer,text);
DROP FUNCTION swl_private.v59_live_batting_scores_by_sector(date,text,text,text,text);

-- ranking_dinamico_v59/reversion_sectores.sql
-- Ejecutar después de reversion_pitcheo.sql y reversion.sql.
-- Una reversión posterior a captura real requiere respaldo del catálogo.
DROP FUNCTION public.swl_v59_set_team_ranking_sector(uuid,text,text);
DROP FUNCTION public.swl_v59_team_ranking_sector(uuid);
DROP FUNCTION public.swl_v59_ranking_sectors(text,text);
DROP VIEW swl_private.v59_current_ranking_sectors;
DROP FUNCTION swl_private.v59_ranking_sector_key(text);
DROP TABLE swl_private.v59_ranking_team_sectors;
COMMIT;
