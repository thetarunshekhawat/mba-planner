-- ============================================================
-- Security hardening 2b/5 — profiles.friend_code becomes owner-only
-- ============================================================
-- RUN ONLY AFTER THE NEW CLIENT IS DEPLOYED. Needs 027a. Revokes table SELECT on profiles and re-grants every column except friend_code, so `select *` on profiles fails.
-- The previous client breaks once this runs. Migration 024 must already be
-- applied (the new client selects profiles.took_applied_ai). Idempotent.
-- Pair: the matching "a" migration must have run first.
-- ============================================================

-- A friend code is a bearer token: whoever has it can add you as a friend and then
-- read your plan. After this, no profiles read (cohort, friend, or admin) returns it;
-- the owner uses get_my_friend_code(). Select named columns (lib/profileColumns.ts).
-- The grant list is computed from the live columns when this runs. A column added
-- to profiles later is NOT readable by `authenticated` until it is granted:
--   GRANT SELECT (new_col) ON public.profiles TO authenticated;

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
