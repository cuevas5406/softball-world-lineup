BEGIN;
SET LOCAL lock_timeout = '5s';
LOCK TABLE public.teams IN ACCESS EXCLUSIVE MODE;
DO $guard$
BEGIN
  IF EXISTS (SELECT FROM public.teams WHERE municipality IS NOT NULL) THEN
    RAISE EXCEPTION 'SWL_TEAM_MUNICIPALITY_HAS_DATA';
  END IF;
END $guard$;
DROP FUNCTION public.swl_v59_create_team_with_municipality(text,text,text);
DROP FUNCTION public.swl_v59_team_municipalities(text);
ALTER TABLE public.teams DROP COLUMN municipality;
DROP TABLE swl_private.v59_team_municipalities;
COMMIT;
