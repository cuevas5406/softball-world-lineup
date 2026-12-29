BEGIN;
-- Ejecutar después de reversion_pitcheo.sql y reversion.sql.
-- Una reversión posterior a captura real requiere respaldo del catálogo.
DROP FUNCTION public.swl_v59_set_team_ranking_sector(uuid,text,text);
DROP FUNCTION public.swl_v59_team_ranking_sector(uuid);
DROP FUNCTION public.swl_v59_ranking_sectors(text,text);
DROP VIEW swl_private.v59_current_ranking_sectors;
DROP FUNCTION swl_private.v59_ranking_sector_key(text);
DROP TABLE swl_private.v59_ranking_team_sectors;
COMMIT;
