-- Propuesta de reversión posterior a instalación. Requiere autorización.
BEGIN;
SET LOCAL lock_timeout = '5s';

DROP FUNCTION public.swl_v59_public_player_stats_page(uuid,timestamptz,uuid,timestamptz,timestamptz,uuid);
DROP FUNCTION public.swl_v59_spectator_box_source(uuid);
DROP FUNCTION public.swl_v59_event_fielding(uuid,bigint);
DROP FUNCTION public.swl_v59_record_fielding_play(uuid,bigint,text,uuid,jsonb,jsonb);
DROP FUNCTION public.swl_v59_set_public_player(boolean);
DROP FUNCTION public.swl_v59_public_players(text,uuid);
DROP FUNCTION public.swl_v59_sponsor_campaigns(uuid[]);
DROP FUNCTION public.swl_v59_manage_sponsor(uuid,integer,jsonb);
DROP FUNCTION swl_private.v59_event_has_fielder(jsonb,uuid);
DROP FUNCTION swl_private.v59_visible_fielding(bigint,uuid);

-- Se conservan los datos de V5.9 bajo RLS y sin permisos directos.
REVOKE ALL ON swl_private.v59_fielding_event, swl_private.v59_public_player,
  swl_private.v59_sponsor_campaign, swl_private.v59_ad_admin
  FROM PUBLIC, anon, authenticated, service_role;

COMMIT;
