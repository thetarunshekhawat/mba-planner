-- ============================================================
-- Security hardening 5b/5 — cohort_whitelist is no longer readable by anon
-- ============================================================
-- RUN ONLY AFTER THE NEW CLIENT IS DEPLOYED. Needs 030a. Drops whitelist_read (USING true), the anon read of every cohort email and name.
-- The previous client breaks once this runs. Migration 024 must already be
-- applied (the new client selects profiles.took_applied_ai). Idempotent.
-- Pair: the matching "a" migration must have run first.
-- ============================================================

DROP POLICY IF EXISTS "whitelist_read" ON cohort_whitelist;
