# Attempts log

Every fix attempt, kept or reverted. See `docs/PLAN.md` section 7.

| Date | Problem | Failing check | Cause | Change | Before -> After | Kept or reverted |
|---|---|---|---|---|---|---|
| 2026-12-18 | CI "format, analyze, test" failed at Install Flutter | CI run 50172151955 | Script committed from Windows without the executable bit (exit 126) | `git update-index --chmod=+x` on the script and the pre-commit hook | fail -> see next CI run | kept |
| 2026-12-18 | (Major, reviewer) Secret check misses Supabase secrets | evals/sec1_secret_rules.sh: default rules MISSED supabase-db-url; low-entropy key and password also passed (reviewer test) | gitleaks default rules have no DB-URL-with-password rule; generic rule only fires on random-looking values | .gitleaks.toml: 3 project rules (DB URL with password, sb_secret_ key, db password assignment); hook and CI use it; eval runs in CI | 1 of 4 missed (+3 low-entropy passed) -> 7 of 7 caught; full history still clean | kept |
| 2026-12-18 | S6: no code email when a guest linked an email (0 of 3) | GUEST1 0/3 "no code email" | Local config had enable_confirmations false, so no code was sent: no ownership proof (whether the email was set at once was not checked) | enable_confirmations true in spikes/s6 config; added a wrong-code check | 0/3 -> 5/5 (wrong code refused 5/5) | kept |
