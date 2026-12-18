# Attempts log

Every fix attempt, kept or reverted. See `docs/PLAN.md` section 7.

| Date | Problem | Failing check | Cause | Change | Before -> After | Kept or reverted |
|---|---|---|---|---|---|---|
| 2026-12-18 | CI "format, analyze, test" failed at Install Flutter | CI run 50172151955 | Script committed from Windows without the executable bit (exit 126) | `git update-index --chmod=+x` on the script and the pre-commit hook | fail -> see next CI run | kept |
| 2026-12-18 | (Major, reviewer) Secret check misses Supabase secrets | evals/sec1_secret_rules.sh: default rules MISSED supabase-db-url; low-entropy key and password also passed (reviewer test) | gitleaks default rules have no DB-URL-with-password rule; generic rule only fires on random-looking values | .gitleaks.toml: 3 project rules (DB URL with password, sb_secret_ key, db password assignment); hook and CI use it; eval runs in CI | 1 of 4 missed (+3 low-entropy passed) -> 7 of 7 caught; full history still clean | kept |
| 2026-12-18 | S1 benchmark reported near-zero frame times (false pass) | S1RESULT logicalSize "0x0" | Benchmark started before the Android window had a size, so the fake finger area was empty and nothing was drawn | Wait for a non-empty canvas; report strokesDrawn; print S1FAIL when fewer than 10 strokes were drawn | false pass -> run refuses to report | kept |
| 2026-12-18 | S1 benchmark drew only 7 strokes | S1FAIL "Only 7 strokes drawn" | Fake finger loop was wider than the phone board (360 logical px), so most touches started off the board | Loop size from the board size, positions clamped inside it | 7 -> 26-27 strokes drawn | kept |
| 2026-12-18 | Baked mode: run took 11.08 s for 10 s of drawing (hidden stutter) | fps 104 vs 120; frame times did not show it | Not found. Added dropped-frame and stroke-end timing to see such gaps | Measurement only, no fix | 4 later runs: 10.01 s, 13-15 dropped, max gap 16.65 ms; not reproduced | kept (measurement) |
| 2026-12-18 | Windows S1 run refused: "Only 4 strokes drawn" | S1FAIL in vectorPaths | The sanity check (>= 10 strokes) mixed up "slow device" with "touches lost": the fake finger moves once per frame, so at 15 fps it starts only 4 strokes | Check now compares strokes started by the fake finger with strokes on the board (must be equal) | refused -> 3 valid runs, sent = drawn in every mode | kept |
