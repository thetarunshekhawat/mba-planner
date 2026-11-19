-- ============================================================
-- Security hardening 2a/5 — friend_code RPCs (safe to run BEFORE the new client)
-- ============================================================
-- Adds get_my_friend_code() and teaches add_friend_by_code() to report
-- 'already_friends'. Both are additive: the previous client never calls the new RPC
-- and already checks for existing friends itself before calling add_friend_by_code.
-- The column-level revoke on profiles.friend_code is in 027b, which must wait until
-- the new client is live. Idempotent (CREATE OR REPLACE).
-- ============================================================

-- ── Owner reads their own code ──────────────────────────────
CREATE OR REPLACE FUNCTION public.get_my_friend_code()
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT p.friend_code FROM public.profiles p WHERE p.id = auth.uid();
$$;

REVOKE ALL ON FUNCTION public.get_my_friend_code() FROM public, anon;
GRANT EXECUTE ON FUNCTION public.get_my_friend_code() TO authenticated;

-- ── add_friend_by_code: report an existing friend ───────────
-- The client used to detect "already friends" by comparing the typed code with
-- each friend's friend_code. It can no longer see friends' codes, so the RPC says
-- so. Body otherwise identical to 015 (demo guard included).
CREATE OR REPLACE FUNCTION add_friend_by_code(p_code text)
RETURNS TABLE(friend_id uuid, friend_name text, friend_email text, specializations text[])
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
#variable_conflict use_column
DECLARE
  v_me     uuid := auth.uid();
  v_friend uuid;
BEGIN
  IF v_me IS NULL THEN
    RAISE EXCEPTION 'not_authenticated';
  END IF;
  IF public.is_demo_user() THEN
    RAISE EXCEPTION 'demo_read_only';
  END IF;

  SELECT id INTO v_friend FROM profiles
    WHERE upper(friend_code) = upper(btrim(p_code));

  IF v_friend IS NULL THEN
    RAISE EXCEPTION 'code_not_found';
  END IF;
  IF v_friend = v_me THEN
    RAISE EXCEPTION 'self_add';
  END IF;
  IF EXISTS (SELECT 1 FROM friendships f WHERE f.viewer_id = v_me AND f.friend_id = v_friend) THEN
    RAISE EXCEPTION 'already_friends';
  END IF;

  INSERT INTO friendships (viewer_id, friend_id, created_by)
    VALUES (v_me, v_friend, v_me)
    ON CONFLICT (viewer_id, friend_id) DO NOTHING;
  INSERT INTO friendships (viewer_id, friend_id, created_by)
    VALUES (v_friend, v_me, v_me)
    ON CONFLICT (viewer_id, friend_id) DO NOTHING;

  RETURN QUERY
    SELECT p.id, p.name, p.email, p.specializations
    FROM profiles p WHERE p.id = v_friend;
END;
$$;

GRANT EXECUTE ON FUNCTION add_friend_by_code(text) TO authenticated;
