BEGIN;
SET LOCAL lock_timeout='5s';
DROP FUNCTION public.swl_pf_backoffice_stadium_catalog();
DROP FUNCTION public.swl_pf_backoffice_stadium_edit(uuid,text,jsonb);
DO $patch$
DECLARE fn regprocedure; before_body text; after_body text; definition text;
BEGIN
  FOR fn,after_body,before_body IN VALUES
    ('public.swl_pf_game_stadium(uuid)'::regprocedure,
      $old$  AND (s.approved OR public.swl_can_manage_roster(c.home_team_id)
                  OR public.swl_can_manage_roster(c.away_team_id))$old$,
      $new$  /* PF95: photo moderation does not gate stadium metadata */$new$),
    ('public.swl_pf_backoffice_stadium_merge(uuid,uuid)'::regprocedure,
      $old$WHERE id=p_target AND approved)$old$, $new$WHERE id=p_target)$new$)
  LOOP
    definition:=pg_get_functiondef(fn);
    IF cardinality(string_to_array(definition,before_body)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF95_CONTRATO_DIFERENTE %',fn; END IF;
    EXECUTE replace(definition,before_body,after_body);
  END LOOP;
END $patch$;
COMMIT;
