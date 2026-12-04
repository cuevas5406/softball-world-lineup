-- Ejecutar solo con autorización independiente. Conserva vínculos y auditoría.
BEGIN;
SET LOCAL lock_timeout = '5s';
REVOKE EXECUTE ON FUNCTION public.swl_v59_player_positions(uuid),
  public.swl_v59_whatsapp_invitation(text,uuid,uuid,text) FROM authenticated;
COMMIT;
