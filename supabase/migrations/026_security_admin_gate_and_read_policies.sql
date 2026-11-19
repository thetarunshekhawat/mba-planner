-- ============================================================
-- Security hardening 1/5 — is_admin() and own-rows-only read policies
-- ============================================================
-- Before this, these tables had SELECT policies of auth.role() = 'authenticated':
-- profiles, course_selections, chatbot_messages, user_events, user_sessions,
-- security_events, admin_ai_queries, friendships. Any signed-in user, including
-- the no-OTP demo account (/api/demo-login), could read every student's rows
-- through the public anon key.
--
-- Now each table is readable by:
--   * the row's owner,
--   * an admin (is_admin(), backed by the admin_users table), and
--   * for profiles and course_selections only, a friend: someone who has a
--     viewer -> friend edge in `friendships`. That is the Friends tab feature
--     (friend names, specializations, and their plan overlay).
--
-- The demo account never gets the friend branch. add_friend_by_code() creates
-- edges in both directions, so a real student adding the demo's friend code would
-- otherwise let the demo account read that student's rows.
--
-- Also here: security_events no longer accepts anon inserts or inserts with a null
-- actor. Every writer already sets actor_id = the caller (app/api/calendar,
-- app/api/chat, app/api/admin/query, app/api/admin-sessions/end, AdminDashboard).
--
-- Not applied by this file: friend_code privacy (027), RPC grants (028),
-- landing_sessions (029), cohort_whitelist (030).
-- ============================================================

-- ── is_admin() ──────────────────────────────────────────────
-- SECURITY DEFINER so it can read admin_users regardless of that table's own
-- RLS. Reports only on the caller (JWT email) and returns a bare boolean.
CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
      FROM public.admin_users a
     WHERE lower(a.email) = lower(COALESCE(auth.jwt() ->> 'email', ''))
  );
$$;

REVOKE ALL ON FUNCTION public.is_admin() FROM public, anon;
GRANT EXECUTE ON FUNCTION public.is_admin() TO authenticated;

-- ── can_view_friend(uuid) ───────────────────────────────────
-- True when the caller has a viewer -> friend edge to p_friend and is not the
-- demo account. SECURITY DEFINER so the policies below do not depend on the
-- friendships policies. Reports only on the caller's own edges.
CREATE OR REPLACE FUNCTION public.can_view_friend(p_friend uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT NOT public.is_demo_user()
     AND EXISTS (
       SELECT 1
         FROM public.friendships f
        WHERE f.viewer_id = auth.uid()
          AND f.friend_id = p_friend
     );
$$;

REVOKE ALL ON FUNCTION public.can_view_friend(uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.can_view_friend(uuid) TO authenticated;

-- ── profiles ────────────────────────────────────────────────
DROP POLICY IF EXISTS "profiles_read_all" ON profiles;
DROP POLICY IF EXISTS "profiles_select_own_friend_admin" ON profiles;
CREATE POLICY "profiles_select_own_friend_admin" ON profiles
  FOR SELECT TO authenticated
  USING (
    id = (SELECT auth.uid())
    OR (SELECT public.is_admin())
    OR public.can_view_friend(id)
  );

-- ── course_selections ───────────────────────────────────────
DROP POLICY IF EXISTS "selections_read_all" ON course_selections;
DROP POLICY IF EXISTS "selections_select_own_friend_admin" ON course_selections;
CREATE POLICY "selections_select_own_friend_admin" ON course_selections
  FOR SELECT TO authenticated
  USING (
    user_id = (SELECT auth.uid())
    OR (SELECT public.is_admin())
    OR public.can_view_friend(user_id)
  );

-- ── friendships ─────────────────────────────────────────────
-- Own outgoing edges only (the client reads viewer_id = me); admins see the graph.
DROP POLICY IF EXISTS "friendships_read_all" ON friendships;
DROP POLICY IF EXISTS "friendships_select_own_or_admin" ON friendships;
CREATE POLICY "friendships_select_own_or_admin" ON friendships
  FOR SELECT TO authenticated
  USING (viewer_id = (SELECT auth.uid()) OR (SELECT public.is_admin()));

-- ── Analytics and chat tables: owner or admin ───────────────
DROP POLICY IF EXISTS "chatbot_messages_read_all" ON chatbot_messages;
DROP POLICY IF EXISTS "chatbot_messages_select_own_or_admin" ON chatbot_messages;
CREATE POLICY "chatbot_messages_select_own_or_admin" ON chatbot_messages
  FOR SELECT TO authenticated
  USING (user_id = (SELECT auth.uid()) OR (SELECT public.is_admin()));

DROP POLICY IF EXISTS "events_read_all" ON user_events;
DROP POLICY IF EXISTS "events_select_own_or_admin" ON user_events;
CREATE POLICY "events_select_own_or_admin" ON user_events
  FOR SELECT TO authenticated
  USING (user_id = (SELECT auth.uid()) OR (SELECT public.is_admin()));

DROP POLICY IF EXISTS "sessions_read_all" ON user_sessions;
DROP POLICY IF EXISTS "sessions_select_own_or_admin" ON user_sessions;
CREATE POLICY "sessions_select_own_or_admin" ON user_sessions
  FOR SELECT TO authenticated
  USING (user_id = (SELECT auth.uid()) OR (SELECT public.is_admin()));

DROP POLICY IF EXISTS "admin_ai_queries_read_auth" ON admin_ai_queries;
DROP POLICY IF EXISTS "admin_ai_queries_select_own_or_admin" ON admin_ai_queries;
CREATE POLICY "admin_ai_queries_select_own_or_admin" ON admin_ai_queries
  FOR SELECT TO authenticated
  USING (actor_id = (SELECT auth.uid()) OR (SELECT public.is_admin()));

-- ── security_events ─────────────────────────────────────────
DROP POLICY IF EXISTS "security_read_authenticated" ON security_events;
DROP POLICY IF EXISTS "security_select_own_or_admin" ON security_events;
CREATE POLICY "security_select_own_or_admin" ON security_events
  FOR SELECT TO authenticated
  USING (actor_id = (SELECT auth.uid()) OR (SELECT public.is_admin()));

-- No anon inserts, no null actor: the actor must be the caller.
DROP POLICY IF EXISTS "security_insert_own" ON security_events;
CREATE POLICY "security_insert_own" ON security_events
  FOR INSERT TO authenticated
  WITH CHECK (auth.uid() = actor_id);
