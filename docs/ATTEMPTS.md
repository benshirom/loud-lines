# Attempts log

Every fix attempt, kept or reverted. See `docs/PLAN.md` section 7.

| Date | Problem | Failing check | Cause | Change | Before -> After | Kept or reverted |
|---|---|---|---|---|---|---|
| 2026-12-18 | CI "format, analyze, test" failed at Install Flutter | CI run 50172151955 | Script committed from Windows without the executable bit (exit 126) | `git update-index --chmod=+x` on the script and the pre-commit hook | fail -> see next CI run | kept |
| 2026-12-18 | (Major, reviewer) Secret check misses Supabase secrets | evals/sec1_secret_rules.sh: default rules MISSED supabase-db-url; low-entropy key and password also passed (reviewer test) | gitleaks default rules have no DB-URL-with-password rule; generic rule only fires on random-looking values | .gitleaks.toml: 3 project rules (DB URL with password, sb_secret_ key, db password assignment); hook and CI use it; eval runs in CI | 1 of 4 missed (+3 low-entropy passed) -> 7 of 7 caught; full history still clean | kept |
| 2026-12-18 | S5 UI test build failed | xcodebuild test: Multiple commands produce -Runner.app/PlugIns/.xctest | UI test target had no PRODUCT_NAME | Set PRODUCT_NAME, no TEST_HOST | build error -> test runs, reaches widget page | kept |
| 2026-12-18 | S5 UI test could not tap Add Widget | XCTAssert No 'Add Widget' button | Button label also holds a + icon; exact label match fails | Match label CONTAINS, tap position as fallback | widget page reached -> see next run | kept |
| 2026-12-18 | S5 UI test, third run | "No Results for Loud Lines" in widget search | Gallery indexes new widgets at its own pace (run 2 found it with the same code) | Stopped after 3 attempts; chose a snapshot test (decision 0008) | 3 failed runs | stopped, redesign chosen |
