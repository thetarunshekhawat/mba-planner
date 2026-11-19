-- ============================================================
-- Security hardening 2/5 — profiles.friend_code is owner-only
-- ============================================================
-- A friend code is a bearer token: whoever has it can add you as a friend and then
-- read your plan. It used to ride along in every profiles read. Now:
--
--   * `authenticated` has column-level SELECT on every profiles column EXCEPT
--     friend_code, so no profiles read (cohort, friend, or admin) can return it.
--     `select *` on profiles therefore fails for signed-in clients; select named
--     columns (lib/profileColumns.ts).
--   * The owner reads their own code through get_my_friend_code().
--   * add_friend_by_code() and regenerate_friend_code() are SECURITY DEFINER and
--     are unaffected. The service role is unaffected.
--
-- The grant list is computed from the live columns when this runs. A column added
-- to profiles later is NOT readable by `authenticated` until it is granted:
--   GRANT SELECT (new_col) ON public.profiles TO authenticated;
-- ============================================================

DO $$
DECLARE
  cols text;
BEGIN
  SELECT string_agg(quote_ident(column_name), ', ' ORDER BY ordinal_position)
    INTO cols
    FROM information_schema.columns
   WHERE table_schema = 'public'
     AND table_name   = 'profiles'
     AND column_name <> 'friend_code';

  REVOKE SELECT ON public.profiles FROM anon, authenticated;
  EXECUTE format('GRANT SELECT (%s) ON public.profiles TO authenticated', cols);
END $$;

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
