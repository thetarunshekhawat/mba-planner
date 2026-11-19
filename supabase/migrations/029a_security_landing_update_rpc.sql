-- ============================================================
-- Security hardening 4a/5 — landing_sessions RPC + admin read (safe BEFORE the new client)
-- ============================================================
-- Adds update_landing_session() (anon + authenticated may call it) and an admin-only
-- SELECT policy. Purely additive: the previous client's anon SELECT/PATCH still work
-- until 029b removes them. Idempotent.
-- ============================================================

DROP POLICY IF EXISTS "landing_select_admin" ON landing_sessions;
CREATE POLICY "landing_select_admin" ON landing_sessions
  FOR SELECT TO authenticated
  USING ((SELECT public.is_admin()));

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
