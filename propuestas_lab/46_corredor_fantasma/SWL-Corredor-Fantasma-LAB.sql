-- Propuesta para LAB wgeziptdoabyicufnrfk. Requiere autorización expresa.
-- Solo modifica la definición de la RPC existente. No modifica ningún partido.
BEGIN;
SET LOCAL search_path = public, extensions;

DO $patch$
DECLARE
  rpc regprocedure := 'public.swl_v56_special_play(uuid,bigint,text,uuid,jsonb)'::regprocedure;
  original_metadata jsonb;
  original text := pg_get_functiondef(rpc);
  tie_condition constant text := ' or g.home_runs <> g.away_runs';
  old_message constant text :=
    'El corredor fantasma requiere entradas extras, marcador empatado y segunda libre.';
  new_message constant text :=
    'El corredor fantasma requiere el inicio de una media entrada extra y bases vacías.';
  patched text;
BEGIN
  IF md5(original) IS DISTINCT FROM '51928fc6375b8cbf270bf0b7ae4f5866' THEN
    RAISE EXCEPTION 'GHOST_RPC_FINGERPRINT_MISMATCH';
  END IF;
  IF (length(original) - length(replace(original, tie_condition, ''))) <> length(tie_condition)
     OR (length(original) - length(replace(original, old_message, ''))) <> length(old_message)
     OR position('or g.inning <= g.swl_regulation_innings' || tie_condition IN original) = 0 THEN
    RAISE EXCEPTION 'GHOST_RPC_PATCH_TARGET_MISMATCH';
  END IF;
  SELECT to_jsonb(p) - 'prosrc' INTO STRICT original_metadata
    FROM pg_proc p WHERE p.oid = rpc;
  patched := replace(replace(original, tie_condition, ''), old_message, new_message);
  EXECUTE patched;
  IF pg_get_functiondef(rpc) IS DISTINCT FROM patched
     OR (SELECT to_jsonb(p) - 'prosrc' FROM pg_proc p WHERE p.oid = rpc)
        IS DISTINCT FROM original_metadata THEN
    RAISE EXCEPTION 'GHOST_RPC_PATCH_VERIFICATION_FAILED';
  END IF;
END
$patch$;

COMMIT;
