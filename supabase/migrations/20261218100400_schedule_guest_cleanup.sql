-- Phase 3 foundation: runs the abandoned-guest clean-up every night (decision 0010).
-- Owns the pg_cron job "cleanup-abandoned-guests". Uses public.cleanup_abandoned_guests from 20261218100300.
-- Used by the database itself; nothing in the app calls it.

create extension if not exists pg_cron;

-- 03:17 UTC, a quiet hour; guests with no board, unseen for 30 days, are removed.
select cron.schedule(
  'cleanup-abandoned-guests',
  '17 3 * * *',
  $$select public.cleanup_abandoned_guests(30)$$
);
