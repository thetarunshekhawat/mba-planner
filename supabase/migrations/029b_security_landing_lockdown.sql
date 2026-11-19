-- ============================================================
-- Security hardening 4b/5 — landing_sessions: no anon read, no free-form update
-- ============================================================
-- RUN ONLY AFTER THE NEW CLIENT IS DEPLOYED. Needs 029a. Drops landing_select_anon, landing_update_anon and landing_read_auth, and leaves anon with INSERT only.
-- The previous client breaks once this runs. Migration 024 must already be
-- applied (the new client selects profiles.took_applied_ai). Idempotent.
-- Pair: the matching "a" migration must have run first.
-- ============================================================

-- Updates now go through update_landing_session() (needs both row id and anon_id);
-- reads are admin-only via landing_select_admin (from 029a).

DROP POLICY IF EXISTS "landing_select_anon" ON landing_sessions;
DROP POLICY IF EXISTS "landing_update_anon" ON landing_sessions;
DROP POLICY IF EXISTS "landing_read_auth"   ON landing_sessions;

REVOKE SELECT, UPDATE, DELETE ON landing_sessions FROM anon;
GRANT INSERT ON landing_sessions TO anon;
