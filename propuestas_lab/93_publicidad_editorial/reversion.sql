BEGIN;
DROP FUNCTION public.swl_pf_carousel();
DROP FUNCTION public.swl_pf_editorial(text,text,uuid,int,jsonb);
-- Preserve drafts, published promotions, campaigns and all Storage objects.
COMMIT;
