BEGIN;
SET LOCAL lock_timeout = '5s';

DO $$
DECLARE
  manager uuid;
  observer uuid;
  home_team constant uuid := 'b62fd8d7-b714-4c1f-b416-2349cdcbf602';
  rival_team constant uuid := 'b62fd8d7-b714-4c1f-b416-2349cdcbf603';
  player constant uuid := 'b62fd8d7-b714-4c1f-b416-2349cdcbf604';
BEGIN
  SELECT id INTO STRICT manager FROM auth.users
    WHERE email = 'pf06-synth-manager-v59@example.invalid'
      AND email_confirmed_at IS NOT NULL AND deleted_at IS NULL;
  SELECT id INTO STRICT observer FROM auth.users
    WHERE email = 'pf06-synth-observer-v59@example.invalid'
      AND email_confirmed_at IS NOT NULL AND deleted_at IS NULL;
  IF manager = observer
     OR EXISTS (SELECT FROM public.teams WHERE id IN (home_team,rival_team))
     OR EXISTS (SELECT FROM public.players WHERE id=player OR universal_id='PF06-SYNTH-V59-01')
     OR EXISTS (SELECT FROM public.team_admins WHERE user_id IN (manager,observer))
     OR EXISTS (SELECT FROM public.team_managers WHERE user_id IN (manager,observer))
  THEN
    RAISE EXCEPTION 'PF06_FIXTURE_NOT_PRISTINE';
  END IF;

  INSERT INTO public.teams(id,name,province) VALUES
    (home_team,'PF06-SYNTH-V59-A','Distrito Nacional'),
    (rival_team,'PF06-SYNTH-V59-B','Distrito Nacional');
  INSERT INTO public.players(id,universal_id,first_name,last_name)
    VALUES(player,'PF06-SYNTH-V59-01','PF06-SYNTH','V59');
  INSERT INTO public.rosters(team_id,player_id,is_refuerzo)
    VALUES(home_team,player,false);
  INSERT INTO public.team_admins(team_id,user_id,status)
    VALUES(home_team,manager,'active');
  IF swl_private.pf99b_can_manage_roster(home_team,manager) IS NOT TRUE
     OR swl_private.pf99b_can_manage_roster(home_team,observer) IS NOT FALSE
     OR swl_private.pf99b_can_manage_roster(rival_team,manager) IS NOT FALSE
  THEN
    RAISE EXCEPTION 'PF06_FIXTURE_ACCESS_MISMATCH';
  END IF;
END
$$;
COMMIT;
