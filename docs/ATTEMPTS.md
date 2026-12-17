# Attempts log

Every fix attempt, kept or reverted. See `docs/PLAN.md` section 7.

| Date | Problem | Failing check | Cause | Change | Before -> After | Kept or reverted |
|---|---|---|---|---|---|---|
| 2026-12-18 | CI "format, analyze, test" failed at Install Flutter | CI run 50172151955 | Script committed from Windows without the executable bit (exit 126) | `git update-index --chmod=+x` on the script and the pre-commit hook | fail -> see next CI run | kept |
