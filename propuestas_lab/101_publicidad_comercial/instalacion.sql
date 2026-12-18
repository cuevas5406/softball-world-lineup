BEGIN;
SET LOCAL lock_timeout = '5s';

CREATE FUNCTION swl_private.pf101_valid_terms(p jsonb)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $$
BEGIN
  IF p IS NULL THEN RETURN true; END IF;
  IF jsonb_typeof(p) IS DISTINCT FROM 'object' OR
     coalesce(p->>'package_code','!') !~ '^[A-Z0-9-]{0,32}$' OR
     coalesce(p->>'goal','') !~ '^[0-9]{1,9}$' OR
     coalesce(p->>'interval_seconds','') !~ '^[0-9]{1,5}$' OR
     coalesce(p->>'exposure_seconds','') !~ '^[0-9]{1,2}$' OR
     coalesce(p->>'priority','') !~ '^[0-9]{1,3}$' THEN RETURN false;
  END IF;
  RETURN (p->>'goal')::int BETWEEN 1 AND 100000000
     AND (p->>'interval_seconds')::int BETWEEN 1 AND 86400
     AND (p->>'exposure_seconds')::int BETWEEN 2 AND 30
     AND (p->>'priority')::int BETWEEN 0 AND 100;
END $$;

CREATE FUNCTION swl_private.pf101_editorial_terms()
RETURNS trigger LANGUAGE plpgsql SET search_path='' AS $$
BEGIN
  IF NOT swl_private.pf101_valid_terms(NEW.draft->'commercial') OR
     NOT swl_private.pf101_valid_terms(NEW.live->'commercial') THEN
    RAISE EXCEPTION 'PF101_INVALID_TERMS' USING ERRCODE='22023';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER pf101_editorial_terms BEFORE INSERT OR UPDATE OF draft,live
ON swl_private.pf93_editorial FOR EACH ROW EXECUTE FUNCTION swl_private.pf101_editorial_terms();
REVOKE ALL ON FUNCTION swl_private.pf101_valid_terms(jsonb),swl_private.pf101_editorial_terms()
FROM PUBLIC,anon,authenticated,service_role;

DO $patch$
DECLARE definition text; original text; replacement text;
BEGIN
  definition:=pg_get_functiondef('public.swl_pf_ad_placement(text,uuid[])'::regprocedure);
  FOR original,replacement IN VALUES
    ($a$'{"zones":true}'::jsonb$a$,$b$'{"zones":true,"commercial":true}'::jsonb$b$),
    ($a$coalesce(e.live->'zones','[]'::jsonb) AS zones$a$,
     $b$coalesce(e.live->'zones','[]'::jsonb) AS zones,e.id AS editorial_id,e.live->'commercial' AS commercial$b$),
    ($a$'enabled',true,'zones',coalesce(live->'zones','[]'))$a$,
     $b$'enabled',true,'zones',coalesce(live->'zones','[]'),'editorial_id',id,'commercial',live->'commercial')$b$)
  LOOP
    IF cardinality(string_to_array(definition,original)) IS DISTINCT FROM 2 THEN
      RAISE EXCEPTION 'PF101_CONTRATO_PLACEMENT_DIFERENTE';
    END IF;
    definition:=replace(definition,original,replacement);
  END LOOP;
  EXECUTE definition;
END $patch$;

CREATE TABLE swl_private.pf101_ad_event (
  editorial_id uuid NOT NULL,
  view_id uuid NOT NULL,
  kind text NOT NULL CHECK(kind IN ('impression','click')),
  session_hash text NOT NULL,
  recorded_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY(editorial_id,view_id,kind)
);
CREATE INDEX pf101_frequency ON swl_private.pf101_ad_event(editorial_id,session_hash,recorded_at DESC)
WHERE kind='impression';
ALTER TABLE swl_private.pf101_ad_event ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE swl_private.pf101_ad_event FROM PUBLIC,anon,authenticated,service_role;

CREATE INDEX pf101_event_retention ON swl_private.pf101_ad_event(recorded_at);

CREATE TABLE swl_private.pf101_ad_monthly (
  editorial_id uuid NOT NULL,
  month_utc date NOT NULL,
  impressions bigint NOT NULL DEFAULT 0,
  clicks bigint NOT NULL DEFAULT 0,
  PRIMARY KEY(editorial_id,month_utc)
);
CREATE INDEX pf101_monthly_retention ON swl_private.pf101_ad_monthly(month_utc);
ALTER TABLE swl_private.pf101_ad_monthly ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE swl_private.pf101_ad_monthly FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION swl_private.pf101_count_event()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
  INSERT INTO swl_private.pf101_ad_monthly AS m(editorial_id,month_utc,impressions,clicks)
  VALUES(NEW.editorial_id,date_trunc('month',NEW.recorded_at AT TIME ZONE 'UTC')::date,
    (NEW.kind='impression')::int,(NEW.kind='click')::int)
  ON CONFLICT(editorial_id,month_utc) DO UPDATE
  SET impressions=m.impressions+excluded.impressions,clicks=m.clicks+excluded.clicks;
  RETURN NEW;
END $$;
CREATE TRIGGER pf101_count_event AFTER INSERT ON swl_private.pf101_ad_event
FOR EACH ROW EXECUTE FUNCTION swl_private.pf101_count_event();

CREATE FUNCTION swl_private.pf101_purge()
RETURNS void LANGUAGE plpgsql SET search_path='' AS $$
BEGIN
  DELETE FROM swl_private.pf101_ad_event WHERE recorded_at <= now()-interval '2160 hours';
  DELETE FROM swl_private.pf101_ad_monthly
    WHERE month_utc < (date_trunc('month',now() AT TIME ZONE 'UTC')-interval '23 months')::date;
END $$;
REVOKE ALL ON FUNCTION swl_private.pf101_count_event(),swl_private.pf101_purge()
FROM PUBLIC,anon,authenticated,service_role;
SELECT cron.schedule('swl-pf101-retention','*/15 * * * *','SELECT swl_private.pf101_purge()');

CREATE FUNCTION public.swl_pf_ad_commercial_event(p_id uuid,p_view uuid,p_kind text,p_placement text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE item record; session_key text; seconds int;
BEGIN
  session_key:=auth.jwt()->>'session_id';
  IF auth.uid() IS NULL OR nullif(session_key,'') IS NULL OR p_view IS NULL OR
     p_kind IS NULL OR p_kind NOT IN ('impression','click') OR
     p_placement IS NULL OR p_placement NOT IN ('banner','carousel') THEN RETURN false;
  END IF;
  SELECT e.live,e.kind INTO item FROM swl_private.pf93_editorial e
  LEFT JOIN swl_private.v59_sponsor_campaign c ON e.campaign_id=c.id
  WHERE e.id=p_id AND e.kind=CASE p_placement WHEN 'banner' THEN 'campaign' ELSE 'carousel' END
    AND e.live->'enabled'='true'::jsonb AND e.live->'commercial' IS NOT NULL
    AND (e.live->>'starts_at')::timestamptz<=now() AND (e.live->>'ends_at')::timestamptz>now()
    AND (e.kind='carousel' OR (c.enabled AND c.starts_at<=now() AND c.ends_at>now()));
  IF NOT FOUND THEN RETURN false; END IF;
  session_key:=md5(session_key);
  PERFORM pg_advisory_xact_lock(hashtextextended(p_id::text||session_key,0));
  IF EXISTS(SELECT FROM swl_private.pf101_ad_event
    WHERE editorial_id=p_id AND view_id=p_view AND kind=p_kind AND session_hash=session_key)
  THEN RETURN true; END IF;
  seconds:=(item.live->'commercial'->>'interval_seconds')::int;
  IF p_kind='impression' AND EXISTS(SELECT FROM swl_private.pf101_ad_event
    WHERE editorial_id=p_id AND session_hash=session_key AND kind='impression'
    AND recorded_at>now()-make_interval(secs=>seconds)) THEN RETURN false; END IF;
  INSERT INTO swl_private.pf101_ad_event(editorial_id,view_id,kind,session_hash)
    VALUES(p_id,p_view,p_kind,session_key) ON CONFLICT DO NOTHING;
  RETURN FOUND;
END $$;

CREATE FUNCTION public.swl_pf_ad_commercial_report()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE result jsonb;
BEGIN
  IF auth.uid() IS NULL OR (auth.jwt()->>'aal') IS DISTINCT FROM 'aal2' OR
     (public.swl_pf_backoffice_capabilities()->>'sponsors') IS DISTINCT FROM 'true'
  THEN RAISE EXCEPTION 'PF101_REPORT_FORBIDDEN' USING ERRCODE='42501'; END IF;
  WITH campaigns AS (
    SELECT e.id, coalesce(e.live->'commercial'->>'package_code','') AS package_code,
      (e.live->'commercial'->>'goal')::int AS goal,
      coalesce(sum(v.impressions),0) AS impressions,
      coalesce(sum(v.clicks),0) AS clicks
    FROM swl_private.pf93_editorial e LEFT JOIN swl_private.pf101_ad_monthly v ON v.editorial_id=e.id
      AND v.month_utc >= (date_trunc('month',now() AT TIME ZONE 'UTC')-interval '23 months')::date
    WHERE e.live->'commercial' IS NOT NULL GROUP BY e.id,e.live
  ), totals AS (
    SELECT *, CASE WHEN package_code='' THEN NULL ELSE sum(goal) OVER (PARTITION BY package_code) END AS package_goal,
      CASE WHEN package_code='' THEN NULL ELSE sum(impressions) OVER (PARTITION BY package_code) END AS package_impressions
    FROM campaigns
  ) SELECT coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.id),'[]'::jsonb) INTO result FROM totals t;
  RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.swl_pf_ad_commercial_event(uuid,uuid,text,text),public.swl_pf_ad_commercial_report()
FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf_ad_commercial_event(uuid,uuid,text,text),public.swl_pf_ad_commercial_report()
TO authenticated;
COMMIT;
