BEGIN;
SET LOCAL lock_timeout = '5s';

-- Read-only bridge for the existing LAB dispatcher. No sports data, queues or triggers change.
CREATE FUNCTION public.swl_v59_notice_window(
  p_notice uuid, p_account uuid, p_session uuid, p_device_hash text, p_receipt boolean
) RETURNS bigint
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT floor(extract(epoch FROM least(
    CASE WHEN n.kind = 'REMINDER' THEN c.scheduled_at ELSE 'infinity'::timestamptz END,
    n.created_at + CASE WHEN n.kind = 'REMINDER' THEN interval '10 minutes' ELSE interval '2 minutes' END
  )))::bigint
  FROM swl_private.v59_notice_delivery q
  JOIN swl_private.v59_notice_inbox n ON n.id = q.notice AND n.account = q.account
  JOIN swl_private.v59_notice_devices d ON d.account = q.account AND d.session_id = q.session_id
    AND encode(sha256(convert_to(d.token,'UTF8')),'hex') = q.token_hash
  LEFT JOIN public.swl_v56_challenges c ON c.id = n.challenge_id
  WHERE q.notice = p_notice AND q.account = p_account AND q.session_id = p_session
    AND q.token_hash = p_device_hash
    AND (q.state = 'CLAIMED' OR (p_receipt AND q.state IN ('SENT','UNKNOWN')))
    AND (n.kind <> 'REMINDER' OR c.scheduled_at IS NOT NULL)
    AND swl_private.v59_notice_deliverable(n.id,d.token)
$$;

REVOKE ALL ON FUNCTION public.swl_v59_notice_window(uuid,uuid,uuid,text,boolean)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_notice_window(uuid,uuid,uuid,text,boolean) TO service_role;

DO $check$
BEGIN
  IF NOT has_function_privilege('service_role','public.swl_v59_notice_window(uuid,uuid,uuid,text,boolean)','EXECUTE')
     OR has_function_privilege('authenticated','public.swl_v59_notice_window(uuid,uuid,uuid,text,boolean)','EXECUTE')
     OR has_function_privilege('anon','public.swl_v59_notice_window(uuid,uuid,uuid,text,boolean)','EXECUTE')
  THEN
    RAISE EXCEPTION 'SWL_NOTICE_WINDOW_PERMISSIONS';
  END IF;
  PERFORM public.swl_v59_notice_window(NULL,NULL,NULL,NULL,false);
END
$check$;
COMMIT;
