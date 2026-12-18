# Attempts log

Every fix attempt, kept or reverted. See `docs/PLAN.md` section 7.

| Date | Problem | Failing check | Cause | Change | Before -> After | Kept or reverted |
|---|---|---|---|---|---|---|
| 2026-12-18 | CI "format, analyze, test" failed at Install Flutter | CI run 50172151955 | Script committed from Windows without the executable bit (exit 126) | `git update-index --chmod=+x` on the script and the pre-commit hook | fail -> see next CI run | kept |
| 2026-12-18 | (Major, reviewer) Secret check misses Supabase secrets | evals/sec1_secret_rules.sh: default rules MISSED supabase-db-url; low-entropy key and password also passed (reviewer test) | gitleaks default rules have no DB-URL-with-password rule; generic rule only fires on random-looking values | .gitleaks.toml: 3 project rules (DB URL with password, sb_secret_ key, db password assignment); hook and CI use it; eval runs in CI | 1 of 4 missed (+3 low-entropy passed) -> 7 of 7 caught; full history still clean | kept |
| 2026-12-18 | WIDGET-1 script stopped before sending | WIDGET1 ERROR at `pidof` | `pidof` exits with an error when no process runs, which is the "app closed" case | Treat that error as "closed" | error -> 1 of 1, then 20 of 20 | kept |
| 2026-12-18 | WIDGET-1 could pass with no widget placed (reviewer) | code read, no failing run | renderAll returned early with no widgets but the service still logged S3WIDGET | renderAll returns a count; log S3WIDGET only if > 0 | builds; re-run on the phone not verified | kept |
