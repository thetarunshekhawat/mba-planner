-- ============================================================
-- Security hardening 5a/5 — is_whitelisted() + admin read (safe BEFORE the new client)
-- ============================================================
-- The login form asks is_whitelisted(email): a case-insensitive exact match that
-- returns only true/false. Additive: the previous client still reads the table
-- through whitelist_read until 030b drops it. Idempotent.
--
-- Other readers are unaffected: handle_new_user() (SECURITY DEFINER),
-- refresh_impact_snapshots() (SECURITY DEFINER, migration 023), and the
-- service-role scripts bypass RLS.
-- ============================================================

CREATE OR REPLACE FUNCTION public.is_whitelisted(p_email text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
      FROM public.cohort_whitelist w
     WHERE lower(w.email) = lower(btrim(p_email))
  );
$$;

REVOKE ALL ON FUNCTION public.is_whitelisted(text) FROM public;
GRANT EXECUTE ON FUNCTION public.is_whitelisted(text) TO anon, authenticated;

DROP POLICY IF EXISTS "whitelist_select_admin" ON cohort_whitelist;
CREATE POLICY "whitelist_select_admin" ON cohort_whitelist
  FOR SELECT TO authenticated
  USING ((SELECT public.is_admin()));
