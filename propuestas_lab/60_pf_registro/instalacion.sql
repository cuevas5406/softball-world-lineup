BEGIN;
SET LOCAL lock_timeout='5s';
create or replace function public.swl_v56_set_position_values(
  p_player_id uuid, p_primary_position text, p_secondary_position text
) returns void
language plpgsql security invoker set search_path = ''
as $$
declare
  primary_pos text := upper(btrim(coalesce(p_primary_position,'')));
  secondary_pos text := nullif(upper(btrim(p_secondary_position)), '');
begin
  if primary_pos not in ('P','C','1B','2B','3B','SS','LF','CF','RF','SF','EP','DH') then
    raise exception 'La posición principal debe ser válida.';
  end if;
  if secondary_pos is not null and (primary_pos = secondary_pos
      or secondary_pos not in ('P','C','1B','2B','3B','SS','LF','CF','RF','SF')) then
    raise exception 'La posición secundaria debe ser válida y distinta de la principal.';
  end if;
  update public.players set primary_position = primary_pos, secondary_position = secondary_pos
    where id = p_player_id;
  if not found then raise exception 'Pelotero no encontrado.'; end if;
end;
$$;

create or replace function public.swl_v56_register_player_positions(
  p_team_id uuid, p_first_name text, p_last_name text, p_jersey_number text,
  p_primary_position text, p_secondary_position text, p_photo_url text
) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  registration jsonb;
  player_id uuid;
begin
  if auth.uid() is null or public.swl_can_manage_roster(p_team_id) is not true then
    raise exception using errcode = '42501', message = 'Registro reservado al mánager autorizado.';
  end if;
  -- Reutiliza el registro actual y su generador SWL; firma verificada en LAB.
  select to_jsonb(r) into strict registration
    from public.swl_register_player(
      p_first_name => p_first_name, p_last_name => p_last_name,
      p_jersey_number => p_jersey_number, p_primary_position => case when upper(btrim(p_primary_position)) = 'DH'
        then 'EP' else p_primary_position end,
      p_photo_url => p_photo_url
    ) as r;
  if coalesce(registration->>'v_player_id', registration->>'player_id', registration->>'id') is null then
    raise exception 'El registro no devolvió el identificador del pelotero; verificar contrato de LAB.';
  end if;
  player_id := coalesce(registration->>'v_player_id', registration->>'player_id', registration->>'id')::uuid;
  perform public.swl_v56_set_position_values(player_id, p_primary_position, p_secondary_position);
  return registration;
end;
$$;

CREATE TABLE IF NOT EXISTS swl_private.pf_player_registration (
  actor uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  team_id uuid NOT NULL REFERENCES public.teams(id) ON DELETE CASCADE,
  request_id uuid NOT NULL,
  payload_hash bytea NOT NULL,
  player_id uuid NOT NULL REFERENCES public.players(id) ON DELETE CASCADE,
  PRIMARY KEY(actor, team_id, request_id)
);
ALTER TABLE swl_private.pf_player_registration ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf_player_registration FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.swl_pf_register_and_sign(
  p_team_id uuid, p_request_id uuid, p_first_name text, p_last_name text,
  p_jersey_number text, p_primary_position text, p_secondary_position text, p_photo_url text
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $registration$
DECLARE
  actor_id uuid := auth.uid();
  first_name text := btrim(coalesce(p_first_name,''));
  last_name text := btrim(coalesce(p_last_name,''));
  jersey text := btrim(coalesce(p_jersey_number,''));
  primary_pos text := coalesce(nullif(upper(btrim(p_primary_position)),''),'EP');
  secondary_pos text := upper(btrim(coalesce(p_secondary_position,'')));
  photo text := btrim(coalesce(p_photo_url,''));
  fingerprint bytea;
  receipt swl_private.pf_player_registration%ROWTYPE;
  result jsonb;
  registered uuid;
BEGIN
  IF actor_id IS NULL OR NOT coalesce(public.swl_can_manage_roster(p_team_id),false) THEN
    RAISE EXCEPTION 'Registro reservado al mánager autorizado.' USING ERRCODE='42501';
  END IF;
  IF p_request_id IS NULL OR length(first_name) NOT BETWEEN 1 AND 100
    OR length(last_name) NOT BETWEEN 1 AND 100 THEN
    RAISE EXCEPTION 'Nombre y apellido obligatorios.' USING ERRCODE='22023';
  END IF;
  fingerprint := sha256(convert_to(jsonb_build_array(first_name,last_name,jersey,primary_pos,secondary_pos,photo)::text,'UTF8'));
  PERFORM pg_advisory_xact_lock(hashtextextended(actor_id::text||':'||p_team_id::text||':'||p_request_id::text,0));
  SELECT * INTO receipt FROM swl_private.pf_player_registration r
    WHERE r.actor=actor_id AND r.team_id=p_team_id AND r.request_id=p_request_id;
  IF FOUND THEN
    IF receipt.payload_hash IS DISTINCT FROM fingerprint THEN
      RAISE EXCEPTION 'PF_REGISTRATION_REPLAY_MISMATCH' USING ERRCODE='22023';
    END IF;
    SELECT jsonb_build_object('player_id',p.id,'universal_id',p.universal_id)
      INTO STRICT result FROM public.players p WHERE p.id=receipt.player_id;
    RETURN result;
  END IF;
  IF primary_pos NOT IN ('P','C','1B','2B','3B','SS','LF','CF','RF','SF','EP','DH') THEN
    RAISE EXCEPTION 'La posición principal debe ser válida.' USING ERRCODE='22023';
  END IF;
  IF secondary_pos<>'' AND (secondary_pos=primary_pos OR
    secondary_pos NOT IN ('P','C','1B','2B','3B','SS','LF','CF','RF','SF')) THEN
    RAISE EXCEPTION 'La posición secundaria debe ser válida y distinta de la principal.' USING ERRCODE='22023';
  END IF;
  result := public.swl_v56_register_player_positions(
    p_team_id,first_name,last_name,jersey,primary_pos,secondary_pos,photo);
  registered := coalesce(result->>'v_player_id',result->>'player_id',result->>'id')::uuid;
  IF registered IS NULL THEN RAISE EXCEPTION 'PF_REGISTRATION_UNCONFIRMED'; END IF;
  PERFORM public.swl_sign_player(p_team_id,registered,false);
  IF NOT EXISTS (SELECT FROM public.rosters r WHERE r.team_id=p_team_id AND r.player_id=registered
      AND r.removed_at IS NULL AND r.is_refuerzo IS FALSE) THEN
    RAISE EXCEPTION 'PF_REGISTRATION_ROSTER_UNCONFIRMED';
  END IF;
  INSERT INTO swl_private.pf_player_registration VALUES
    (actor_id,p_team_id,p_request_id,fingerprint,registered);
  RETURN (SELECT jsonb_build_object('player_id',p.id,'universal_id',p.universal_id)
          FROM public.players p WHERE p.id=registered);
END
$registration$;

REVOKE ALL ON FUNCTION public.swl_pf_register_and_sign(uuid,uuid,text,text,text,text,text,text)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf_register_and_sign(uuid,uuid,text,text,text,text,text,text)
  TO authenticated;

DO $check$
BEGIN
  IF has_function_privilege('anon','public.swl_v56_register_player_positions(uuid,text,text,text,text,text,text)','EXECUTE')
    OR NOT has_function_privilege('authenticated','public.swl_v56_register_player_positions(uuid,text,text,text,text,text,text)','EXECUTE')
    OR to_regprocedure('public.swl_sign_player(uuid,uuid,boolean)') IS NULL
    OR NOT has_function_privilege('authenticated','public.swl_pf_register_and_sign(uuid,uuid,text,text,text,text,text,text)','EXECUTE')
    OR has_function_privilege('anon','public.swl_pf_register_and_sign(uuid,uuid,text,text,text,text,text,text)','EXECUTE')
    OR has_function_privilege('authenticated','public.swl_v56_set_position_values(uuid,text,text)','EXECUTE') THEN
    RAISE EXCEPTION 'PF_01_PERMISOS';
  END IF;
END
$check$;
COMMIT;
