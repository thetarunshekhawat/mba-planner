-- ============================================================
-- Security hardening 3/5 — lock down two SECURITY DEFINER functions
-- ============================================================
-- On Supabase, new functions in `public` are granted EXECUTE to anon and
-- authenticated by default privileges, and `REVOKE ... FROM public` does not
-- remove those. So both functions below were callable by anyone with the anon key.

-- get_user_last_sign_in(): returned every user's last_sign_in_at. Only the admin
-- dashboard calls it (browser, signed in), so `authenticated` keeps EXECUTE, but
-- the body now returns rows only for admins. anon and public lose EXECUTE.
CREATE OR REPLACE FUNCTION get_user_last_sign_in()
RETURNS TABLE(user_id uuid, last_sign_in_at timestamptz)
LANGUAGE sql SECURITY DEFINER
SET search_path = public
AS $$
  SELECT u.id, u.last_sign_in_at
    FROM auth.users u
   WHERE public.is_admin();
$$;

REVOKE ALL ON FUNCTION get_user_last_sign_in() FROM public, anon, authenticated;
GRANT EXECUTE ON FUNCTION get_user_last_sign_in() TO authenticated;

-- refresh_impact_snapshots(): recomputes the cohort stats rows. Only the
-- /api/impact/refresh cron (service role) runs it.
REVOKE ALL ON FUNCTION public.refresh_impact_snapshots() FROM public, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.refresh_impact_snapshots() TO service_role;
