-- Contrato PF-02 observado en LAB. Solo para PostgreSQL desechable.
ALTER TABLE public.team_admins ADD COLUMN id uuid NOT NULL DEFAULT gen_random_uuid(),
  ADD COLUMN created_at timestamptz NOT NULL DEFAULT now();
CREATE TABLE swl_private.team_owner(team_id uuid PRIMARY KEY, admin_id uuid NOT NULL);
ALTER ROLE service_role BYPASSRLS;
GRANT USAGE ON SCHEMA auth, swl_private TO authenticated;
CREATE OR REPLACE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $uid$
 SELECT coalesce(nullif(current_setting('request.jwt.claim.sub',true),''),
   nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'sub')::uuid
$uid$;
ALTER TABLE public.teams ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.team_admins ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.team_managers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.rosters ENABLE ROW LEVEL SECURITY;
ALTER TABLE swl_private.team_owner ENABLE ROW LEVEL SECURITY;
ALTER TABLE swl_private.player_identity ENABLE ROW LEVEL SECURITY;
GRANT ALL ON public.teams,public.team_managers TO anon,authenticated,service_role;
GRANT SELECT,TRUNCATE,REFERENCES,TRIGGER ON public.team_admins TO anon,authenticated;
GRANT ALL ON public.team_admins,public.rosters TO service_role;
CREATE POLICY swl_teams_read ON public.teams FOR SELECT TO anon,authenticated USING (true);
CREATE POLICY swl_admins_read_self ON public.team_admins FOR SELECT TO authenticated USING (user_id=(SELECT auth.uid()));
CREATE POLICY swl_managers_read_self ON public.team_managers FOR SELECT TO authenticated USING (user_id=(SELECT auth.uid()));
CREATE POLICY swl_v55_rosters_read_managed_game ON public.rosters FOR SELECT TO authenticated USING (
 EXISTS(SELECT FROM public.teams t WHERE t.id=rosters.team_id AND t.created_by=(SELECT auth.uid())) OR
 EXISTS(SELECT FROM public.swl_live_games g WHERE (g.home_team_id=rosters.team_id OR g.away_team_id=rosters.team_id)
   AND ((SELECT auth.uid())=g.home_manager_id OR (SELECT auth.uid())=g.away_manager_id))
);
CREATE OR REPLACE FUNCTION swl_private.v58_owner(p_team uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  SELECT a.user_id FROM public.team_admins a JOIN public.teams t ON t.id=a.team_id
    LEFT JOIN swl_private.team_owner o ON o.team_id=t.id
  WHERE a.team_id=p_team AND a.status='active'
  ORDER BY (a.id IS NOT DISTINCT FROM o.admin_id) DESC,
           (a.user_id IS NOT DISTINCT FROM t.created_by) DESC,a.created_at,a.id LIMIT 1
$function$;
CREATE OR REPLACE FUNCTION swl_private.v58_check_link_issuer(p_actor uuid, p_team uuid, p_player uuid, p_target uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
BEGIN
  PERFORM 1 FROM public.team_admins a
  WHERE a.team_id=p_team AND a.user_id=p_actor AND a.status='active' FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Se requiere administración activa del equipo.' USING ERRCODE='42501'; END IF;
  PERFORM 1 FROM public.rosters r
  WHERE r.team_id=p_team AND r.player_id=p_player AND NOT r.is_refuerzo AND r.removed_at IS NULL FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'La ficha debe pertenecer al roster principal.' USING ERRCODE='42501'; END IF;
  IF p_target=p_actor OR (
    (EXISTS (SELECT 1 FROM public.team_admins a WHERE a.team_id=p_team AND a.user_id=p_target AND a.status='active')
     OR EXISTS (SELECT 1 FROM public.team_managers m WHERE m.team_id=p_team AND m.user_id=p_target
       AND m.status='active' AND m.starts_at<=now() AND (m.expires_at IS NULL OR m.expires_at>now())))
    AND p_actor IS DISTINCT FROM swl_private.v58_owner(p_team)
  ) THEN
    RAISE EXCEPTION 'La cuenta de mánager requiere verificación independiente.' USING ERRCODE='42501';
  END IF;
END $function$;
REVOKE ALL ON FUNCTION swl_private.v58_check_link_issuer(uuid,uuid,uuid,uuid)
  FROM PUBLIC,anon,authenticated,service_role;
