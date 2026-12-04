BEGIN;
-- Conserva las plantillas guardadas para una futura restauración autorizada.
REVOKE EXECUTE ON FUNCTION public.swl_v59_lineup_templates(uuid,uuid,text,integer,uuid,text,jsonb)
  FROM authenticated;
DROP FUNCTION public.swl_v59_lineup_templates(uuid,uuid,text,integer,uuid,text,jsonb);
DROP FUNCTION swl_private.v59_lineup_template_snapshot(uuid,jsonb);
ALTER TABLE swl_private.v59_lineup_templates RENAME TO v59_lineup_templates_archive;
COMMIT;
