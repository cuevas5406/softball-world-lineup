DO $integrity$
BEGIN
  IF (SELECT snapshot FROM swl_v59_integrity)
     IS DISTINCT FROM (SELECT snapshot FROM swl_v59_integrity_before) THEN
    RAISE EXCEPTION 'El rollback alteró datos, definición o permisos preexistentes';
  END IF;
  IF to_regclass('swl_private.v59_public_player') IS NOT NULL
     OR to_regclass('swl_private.v59_sponsor_campaign') IS NOT NULL
     OR to_regclass('swl_private.v59_ad_admin') IS NOT NULL
     OR to_regprocedure('public.swl_v59_record_fielding_play(uuid,bigint,text,uuid,jsonb,jsonb)') IS NOT NULL
     OR to_regprocedure('public.swl_v59_public_players(text,uuid)') IS NOT NULL
     OR to_regprocedure('public.swl_v59_set_public_player(boolean)') IS NOT NULL
     OR to_regprocedure('public.swl_v59_public_player_stats_page(uuid,timestamptz,uuid,timestamptz,timestamptz,uuid)') IS NOT NULL
     OR to_regprocedure('public.swl_v59_sponsor_campaigns(uuid[])') IS NOT NULL
     OR to_regprocedure('swl_private.v59_event_has_fielder(jsonb,uuid)') IS NOT NULL
     OR to_regprocedure('public.swl_v59_manage_sponsor(uuid,integer,jsonb)') IS NOT NULL THEN
    RAISE EXCEPTION 'Quedaron objetos de V5.9 después del rollback';
  END IF;
END;
$integrity$;

SELECT 'SWL_V59_ROLLBACK_VERIFIED';
