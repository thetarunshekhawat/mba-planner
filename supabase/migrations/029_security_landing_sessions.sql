-- ============================================================
-- Security hardening 4/5 — landing_sessions: no anon read, no free-form update
-- ============================================================
-- Before: anon could SELECT every row and UPDATE any row (USING true), and any
-- signed-in user could read all rows.
--
-- Now:
--   * anon keeps INSERT only (the landing page creates its own row).
--   * anon SELECT and UPDATE are gone. Updates go through
--     update_landing_session(), which needs BOTH the row id and the row's anon_id
--     (the browser-tab UUID, never exposed to other visitors), and can only set
--     the funnel columns below. user_id can be linked once, never rewritten.
--   * Reads are admin-only (the admin dashboard is the only reader).
-- hooks/useLandingAnalytics.ts calls the RPC instead of PATCHing the table.
-- ============================================================

DROP POLICY IF EXISTS "landing_select_anon" ON landing_sessions;
DROP POLICY IF EXISTS "landing_update_anon" ON landing_sessions;
DROP POLICY IF EXISTS "landing_read_auth"   ON landing_sessions;
DROP POLICY IF EXISTS "landing_select_admin" ON landing_sessions;

CREATE POLICY "landing_select_admin" ON landing_sessions
  FOR SELECT TO authenticated
  USING ((SELECT public.is_admin()));

REVOKE SELECT, UPDATE, DELETE ON landing_sessions FROM anon;
GRANT INSERT ON landing_sessions TO anon;

CREATE OR REPLACE FUNCTION public.update_landing_session(
  p_id                        uuid,
  p_anon_id                   text,
  p_first_ring_interaction_at timestamptz DEFAULT NULL,
  p_ring_interaction_ms       integer     DEFAULT NULL,
  p_login_attempted           boolean     DEFAULT NULL,
  p_login_succeeded           boolean     DEFAULT NULL,
  p_abandoned                 boolean     DEFAULT NULL,
  p_user_id                   uuid        DEFAULT NULL
)
RETURNS void
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
  UPDATE public.landing_sessions s
     SET first_ring_interaction_at = COALESCE(s.first_ring_interaction_at, p_first_ring_interaction_at),
         ring_interaction_ms       = COALESCE(p_ring_interaction_ms, s.ring_interaction_ms),
         login_attempted           = COALESCE(p_login_attempted, s.login_attempted),
         login_succeeded           = COALESCE(p_login_succeeded, s.login_succeeded),
         abandoned                 = COALESCE(p_abandoned, s.abandoned),
         user_id                   = COALESCE(s.user_id, p_user_id)
   WHERE s.id = p_id
     AND s.anon_id = p_anon_id;
$$;

REVOKE ALL ON FUNCTION public.update_landing_session(uuid, text, timestamptz, integer, boolean, boolean, boolean, uuid) FROM public;
GRANT EXECUTE ON FUNCTION public.update_landing_session(uuid, text, timestamptz, integer, boolean, boolean, boolean, uuid) TO anon, authenticated;
