INSERT INTO swl_private.v59_notice_inbox SELECT 1 WHERE false;
DO $$BEGIN IF EXISTS(SELECT FROM net.calls) THEN RAISE EXCEPTION 'wake on empty statement'; END IF; END$$;
INSERT INTO swl_private.v59_notice_inbox VALUES(1),(2);
DO $$DECLARE token uuid; BEGIN
 IF (SELECT count(*) FROM net.calls)<>1 THEN RAISE EXCEPTION 'expected one wake per batch'; END IF;
 SELECT (split_part(headers->>'Authorization',' ',2))::uuid INTO token FROM net.calls;
 IF NOT public.swl_v59_notice_redeem_wake(token) OR public.swl_v59_notice_redeem_wake(token) THEN RAISE EXCEPTION 'wake not one-use'; END IF;
 IF EXISTS(SELECT FROM net.calls WHERE url <> 'https://epqyabaegmyjtwqezvbc.supabase.co/functions/v1/swl-fcm-dispatch?wake=1') THEN RAISE EXCEPTION 'wrong target'; END IF;
END$$;
INSERT INTO swl_private.v59_notice_wake VALUES(gen_random_uuid(),now()-interval '1 minute');
SELECT swl_private.swl_oficial_notice_cron();
DO $$BEGIN IF (SELECT count(*) FROM net.calls)<>2 OR (SELECT count(*) FROM public.ticks)<>1 OR EXISTS(SELECT FROM swl_private.v59_notice_wake WHERE expires_at<=now()) THEN RAISE EXCEPTION 'cron fallback failed'; END IF; END$$;
ALTER TABLE net.calls ADD CONSTRAINT test_failure CHECK (false) NOT VALID;
INSERT INTO swl_private.v59_notice_inbox VALUES(3);
DO $$BEGIN IF NOT EXISTS(SELECT FROM swl_private.v59_notice_inbox WHERE id=3) OR (SELECT count(*) FROM net.calls)<>2 THEN RAISE EXCEPTION 'transaction not preserved'; END IF; END$$;
