BEGIN;
SET LOCAL lock_timeout = '5s';
DO $$ BEGIN
  IF to_regclass('swl_private.pf_challenge_cancel') IS NULL
     OR to_regclass('swl_private.pf_backoffice_audit') IS NULL THEN
    RAISE EXCEPTION 'PF_ARCHIVE_PREREQUISITES';
  END IF;
END $$;

CREATE TABLE swl_private.pf_challenge_archive_operator (
  account_id uuid PRIMARY KEY REFERENCES auth.users(id)
);
CREATE TABLE swl_private.pf_challenge_archive (
  challenge_id uuid PRIMARY KEY REFERENCES public.swl_v56_challenges(id),
  revision integer NOT NULL CHECK (revision > 0),
  state text NOT NULL CHECK (state IN ('REQUESTED','ARCHIVED','RESTORED')),
  requested_by uuid NOT NULL,
  source_status text NOT NULL CHECK (source_status IN ('CANCELLED','REJECTED'))
);
ALTER TABLE swl_private.pf_challenge_archive_operator ENABLE ROW LEVEL SECURITY;
ALTER TABLE swl_private.pf_challenge_archive ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf_challenge_archive_operator, swl_private.pf_challenge_archive
  FROM PUBLIC, anon, authenticated, service_role;

CREATE INDEX pf_backoffice_archive_audit_target
  ON swl_private.pf_backoffice_audit (target_id, id DESC)
  WHERE action IN ('challenge_archive_request','challenge_archive_approve','challenge_archive_restore');

CREATE FUNCTION swl_private.pf_challenge_archive_require()
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
  IF auth.uid() IS NULL OR auth.jwt()->>'aal' IS DISTINCT FROM 'aal2'
     OR NOT EXISTS (SELECT FROM auth.sessions s WHERE s.user_id=auth.uid()
          AND s.id::text=auth.jwt()->>'session_id'
          AND (s.not_after IS NULL OR s.not_after>clock_timestamp()) FOR SHARE)
     OR NOT EXISTS (SELECT FROM swl_private.pf_challenge_archive_operator
                    WHERE account_id = auth.uid() FOR SHARE) THEN
    RAISE EXCEPTION 'PF_ARCHIVE_ACCESS' USING ERRCODE='42501';
  END IF;
END $$;
REVOKE ALL ON FUNCTION swl_private.pf_challenge_archive_require()
  FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.swl_pf_backoffice_capabilities()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE sponsors boolean := false; stadiums boolean := false; archive boolean := false;
BEGIN
 BEGIN PERFORM swl_private.pf_backoffice_require('sponsors'); sponsors:=true;
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN PERFORM swl_private.pf_backoffice_require('stadiums'); stadiums:=true;
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN PERFORM swl_private.pf_challenge_archive_require(); archive:=true;
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 RETURN jsonb_build_object('sponsors',sponsors,'stadiums',stadiums,'archive',archive);
END $$;

CREATE FUNCTION public.swl_pf_backoffice_archive_read(p_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
  PERFORM swl_private.pf_challenge_archive_require();
  RETURN (
    SELECT jsonb_build_object('id', c.id, 'scheduled_at', c.scheduled_at,
      'home_team_id', c.home_team_id, 'away_team_id', c.away_team_id,
      'status', c.status, 'state', coalesce(a.state, 'AVAILABLE'),
      'revision', coalesce(a.revision, 0),
      'can_approve', a.state = 'REQUESTED' AND a.requested_by <> auth.uid(),
      'history', coalesce((
        SELECT jsonb_agg(jsonb_build_object('action', audit.action, 'at', audit.recorded_at)
                         ORDER BY audit.id DESC)
        FROM (
          SELECT id, action, recorded_at FROM swl_private.pf_backoffice_audit
          WHERE target_id=c.id AND action IN ('challenge_archive_request',
            'challenge_archive_approve','challenge_archive_restore')
          ORDER BY id DESC LIMIT 20
        ) audit
      ),'[]'::jsonb))
    FROM public.swl_v56_challenges c
    LEFT JOIN swl_private.pf_challenge_archive a ON a.challenge_id = c.id
    WHERE c.id = p_id AND c.status IN ('CANCELLED','REJECTED') AND c.game_id IS NULL
      AND NOT EXISTS (SELECT FROM swl_private.pf_challenge_cancel p
        WHERE p.challenge_id = c.id AND p.state = 'PENDING')
  );
END $$;

CREATE FUNCTION public.swl_pf_backoffice_archive_act(
  p_id uuid, p_revision integer, p_action text, p_confirm uuid
)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE
  c public.swl_v56_challenges%ROWTYPE;
  a swl_private.pf_challenge_archive%ROWTYPE;
  next_state text;
BEGIN
  PERFORM swl_private.pf_challenge_archive_require();
  IF p_id IS NULL OR p_confirm IS DISTINCT FROM p_id
     OR p_action IS NULL OR p_action NOT IN ('request','approve','restore') THEN
    RAISE EXCEPTION 'PF_ARCHIVE_CONFIRMATION' USING ERRCODE='22023';
  END IF;
  SELECT * INTO c FROM public.swl_v56_challenges WHERE id=p_id FOR UPDATE;
  IF NOT FOUND OR c.game_id IS NOT NULL OR c.status NOT IN ('CANCELLED','REJECTED')
     OR EXISTS (SELECT FROM swl_private.pf_challenge_cancel p
                WHERE p.challenge_id=c.id AND p.state='PENDING') THEN
    RAISE EXCEPTION 'PF_ARCHIVE_DEPENDENCY' USING ERRCODE='55000';
  END IF;
  SELECT * INTO a FROM swl_private.pf_challenge_archive WHERE challenge_id=c.id;
  IF p_revision IS DISTINCT FROM coalesce(a.revision,0) THEN
    RAISE EXCEPTION 'PF_ARCHIVE_STALE' USING ERRCODE='40001';
  END IF;
  IF p_action='request' AND (a.state IS NULL OR a.state='RESTORED') THEN
    next_state := 'REQUESTED';
  ELSIF p_action='approve' AND a.state='REQUESTED'
        AND a.requested_by<>auth.uid() AND a.source_status=c.status THEN
    next_state := 'ARCHIVED';
  ELSIF p_action='restore' AND a.state IN ('REQUESTED','ARCHIVED') THEN
    next_state := 'RESTORED';
  ELSE
    RAISE EXCEPTION 'PF_ARCHIVE_TRANSITION' USING ERRCODE='42501';
  END IF;

  INSERT INTO swl_private.pf_challenge_archive VALUES
    (c.id, coalesce(a.revision,0)+1, next_state,
     CASE WHEN p_action='request' THEN auth.uid() ELSE a.requested_by END, c.status)
  ON CONFLICT(challenge_id) DO UPDATE SET revision=EXCLUDED.revision,
    state=EXCLUDED.state, requested_by=EXCLUDED.requested_by, source_status=EXCLUDED.source_status;
  INSERT INTO swl_private.pf_backoffice_audit(account_id, action, target_id)
    VALUES(auth.uid(), 'challenge_archive_' || p_action, c.id);
  RETURN jsonb_build_object('revision', coalesce(a.revision,0)+1, 'state', next_state);
END $$;

CREATE FUNCTION public.swl_pf_archived_agenda_ids(p_team uuid, p_ids uuid[])
RETURNS SETOF uuid LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
  SELECT a.challenge_id
  FROM swl_private.pf_challenge_archive a
  JOIN public.swl_v56_challenges c ON c.id=a.challenge_id
  WHERE auth.uid() IS NOT NULL AND public.swl_can_manage_roster(p_team) IS TRUE
    AND cardinality(p_ids) <= 60 AND c.id = ANY(p_ids)
    AND p_team IN (c.home_team_id, c.away_team_id)
    AND a.state='ARCHIVED' AND c.status=a.source_status AND c.game_id IS NULL;
$$;

REVOKE ALL ON FUNCTION public.swl_pf_backoffice_archive_read(uuid), public.swl_pf_backoffice_archive_act(uuid,integer,text,uuid),
  public.swl_pf_archived_agenda_ids(uuid,uuid[]) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf_backoffice_archive_read(uuid), public.swl_pf_backoffice_archive_act(uuid,integer,text,uuid),
  public.swl_pf_archived_agenda_ids(uuid,uuid[]) TO authenticated;

COMMIT;
