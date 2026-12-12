BEGIN;
SET LOCAL lock_timeout = '3s';
DO $directory$
DECLARE
  rpc regprocedure := 'public.swl_v59_fan_players(text,uuid,uuid,integer,integer)'::regprocedure;
  definition text := pg_get_functiondef(rpc);
  metadata jsonb;
  old_clause constant text := $clause$AND (p_player_id IS NOT NULL OR p_team_id IS NOT NULL OR length(q.term) BETWEEN 2 AND 100)$clause$;
  new_clause constant text := $clause$AND (p_player_id IS NOT NULL OR p_team_id IS NOT NULL OR p_term = '' OR length(q.term) BETWEEN 2 AND 100)$clause$;
BEGIN
  IF to_regprocedure('swl_private.v59_fan_can_list(uuid)') IS NULL
    OR position('swl_private.v59_fan_can_list(p.id)' IN definition) = 0
    OR position('auth.uid() IS NOT NULL' IN definition) = 0
    OR array_length(string_to_array(definition, old_clause), 1) IS DISTINCT FROM 2
  THEN
    RAISE EXCEPTION 'PF86_RPC_INESPERADA';
  END IF;
  SELECT to_jsonb(p) - 'prosrc' INTO STRICT metadata FROM pg_proc p WHERE oid = rpc;
  EXECUTE replace(definition, old_clause, new_clause);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(p) - 'prosrc' FROM pg_proc p WHERE oid = rpc)
  THEN
    RAISE EXCEPTION 'PF86_METADATOS_RPC_MODIFICADOS';
  END IF;
END
$directory$;
COMMIT;
