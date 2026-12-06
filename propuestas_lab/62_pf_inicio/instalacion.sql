BEGIN;
SET LOCAL lock_timeout='5s';
CREATE OR REPLACE FUNCTION swl_private.v59_notice_start_guard() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF OLD.status='SCHEDULED' AND NEW.status='IN_PROGRESS' AND EXISTS(
   SELECT FROM public.swl_v56_challenges WHERE game_id=OLD.id AND status='ACCEPTED' AND scheduled_at>now()+interval '30 minutes'
 ) THEN RAISE EXCEPTION 'SWL_EARLY_START_APPROVAL_REQUIRED'; END IF;
 RETURN NEW;
END $$;
CREATE OR REPLACE FUNCTION swl_private.v59_notice_game() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE kind text; title text;
BEGIN
 IF NEW.status IS DISTINCT FROM OLD.status THEN
   CASE NEW.status
     WHEN 'IN_PROGRESS' THEN
       UPDATE swl_private.v59_notice_inbox n SET invalidated_at=now()
       WHERE n.kind='REMINDER' AND n.invalidated_at IS NULL AND
         (n.game_id=NEW.id OR EXISTS(SELECT FROM public.swl_v56_challenges c
            WHERE c.id=n.challenge_id AND c.game_id=NEW.id));
       kind:='START'; title:='Inició el partido';
     WHEN 'FINAL' THEN kind:='FINAL'; title:='Finalizó el partido';
     WHEN 'OFFICIAL' THEN kind:='OFFICIAL'; title:='Resultado oficial disponible';
     ELSE RETURN NEW;
   END CASE;
   PERFORM swl_private.v59_notice_emit(NEW.id||':'||kind,kind,title,
     'Consulta la pizarra del encuentro.',NEW.home_team_id,NEW.away_team_id,NEW.id,NULL);
 END IF;
 RETURN NEW;
END $$;

DO $check$
BEGIN
  IF has_function_privilege('authenticated','swl_private.v59_notice_start_guard()','EXECUTE')
     OR has_function_privilege('anon','swl_private.v59_notice_game()','EXECUTE') THEN
    RAISE EXCEPTION 'PF_21_PERMISOS';
  END IF;
END
$check$;
CREATE OR REPLACE FUNCTION public.swl_v59_notice_tick() RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE r record; processed integer:=0;
BEGIN
 FOR r IN SELECT n.*,c.home_team_id,c.away_team_id,c.game_id
   FROM swl_private.v59_notice_reminders n JOIN public.swl_v56_challenges c ON c.id=n.challenge
   LEFT JOIN public.swl_live_games g ON g.id=c.game_id
   WHERE NOT n.emitted AND n.due_at<=now() AND n.starts_at>now()
     AND c.status='ACCEPTED' AND c.scheduled_at=n.starts_at
     AND (c.game_id IS NULL OR g.status='SCHEDULED')
   ORDER BY n.due_at LIMIT 100 FOR UPDATE OF n SKIP LOCKED
 LOOP
   -- Serialize the eligibility check with the update that starts the game.
   -- A locked game is deferred to the next tick, including on rollback.
   IF r.game_id IS NOT NULL THEN
     PERFORM 1 FROM public.swl_live_games g
       WHERE g.id=r.game_id AND g.status='SCHEDULED' FOR SHARE SKIP LOCKED;
     IF NOT FOUND THEN CONTINUE; END IF;
   END IF;
   IF r.due_at >= now()-interval '5 minutes' THEN
     PERFORM swl_private.v59_notice_emit(r.challenge||':reminder:'||extract(epoch FROM r.starts_at)||':'||r.minutes,
       'REMINDER',CASE r.minutes WHEN 1440 THEN 'Partido en 24 horas' WHEN 60 THEN 'Partido en 1 hora'
         ELSE 'Partido en 15 minutos' END,'Consulta los datos de la Agenda.',
       r.home_team_id,r.away_team_id,r.game_id,r.challenge);
   END IF;
   UPDATE swl_private.v59_notice_reminders SET emitted=true WHERE challenge=r.challenge AND minutes=r.minutes;
   processed:=processed+1;
 END LOOP;
 RETURN processed;
END $$;

COMMIT;
