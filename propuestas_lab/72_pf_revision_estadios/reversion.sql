BEGIN;
DROP FUNCTION public.swl_pf_stadium_review_decision(uuid,boolean);
DROP FUNCTION public.swl_pf_stadium_picture(uuid,uuid);
DROP FUNCTION public.swl_pf_stadium_review_queue();
DROP FUNCTION public.swl_pf_stadium_submit_with_photo(uuid,text,text,text,text,text,numeric,numeric,text);
-- Se conservan fotos y revisores privados.
COMMIT;
