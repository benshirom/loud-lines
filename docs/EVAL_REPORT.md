# Eval report

Thresholds and IDs: docs/PLAN.md section 7.

## Phase 0 (2026-12-18)

Only SEC-1 applies in Phase 0. All other evals start in later phases.

| ID | Result | Threshold | Evidence | Change since previous phase |
|---|---|---|---|---|
| SEC-1 (secrets) | pass | no secrets in repo or history | CI `secret scan` (gitleaks over full history with .gitleaks.toml); push protection rejected a fake GitHub token (GH013); local pre-commit hook blocked a fake AWS key | first run |
| SEC-1 (scanner coverage) | pass, 7 of 7 | every project secret kind is caught | `evals/sec1_secret_rules.sh`: Supabase DB URL with password, sb_secret_ key, DB password assignments, random and low-entropy values. Was 1 of 4 missed with default rules (reviewer finding, docs/ATTEMPTS.md) | new |
| SEC-1 (dependencies) | pass (trivial) | no high-severity issue without a written decision | app has no third-party runtime dependencies yet; Dependabot alerts on | first run |

## Phase 0 exit gate

| Item | Result | Evidence |
|---|---|---|
| Empty app runs on Android | pass (emulator, API 36) | docs/evidence/phase-0/android-empty-app.png |
| Empty app runs on Windows | pass | docs/evidence/phase-0/windows-empty-app.png |
| iOS compiles in CI | pass (simulator build, no signing) | CI run 50175464024, job `build ios (no signing)` |
| All checks green | pass | CI run 50175464024 |
| A test secret is blocked | pass | see SEC-1 |

Not verified in Phase 0: the app on Ben's real phone (Phase 1, spike S1).

## Phase 1: feasibility spike (2026-12-18)

Spike code and evidence live on branches `phase-1/s1-drawing` ... `phase-1/s6-guest` (PRs #5-#10).

| ID | Result | Threshold | Evidence | Change |
|---|---|---|---|---|
| PERF-1 (S1) | **pass** with baked layer: 118.6-118.9 fps, 100% of frames within 16.7 ms, p95 raster ~1 ms (vector paths: fail, 44 fps) | 95% within 16.7 ms, 2,000 strokes, Ben's phone | `evals/perf1_s1_android.ps1`, `docs/evidence/phase-1/s1-*.json`, decision 0003 | first run |
| PERF-1 Windows (S1, info) | pass with baked layer, 51-61 fps on a 50 Hz report, 0 dropped | same, on Ben's PC | `evals/perf1_s1_windows.ps1` | first run |
| Rebuild after undo (S1, info) | **finding**: 75-83 ms freeze on the phone with a full rebuild | proposed PERF-3: at most 2 dropped refreshes | decision 0003 | new eval PERF-3 added to plan |
| SYNC-1 (S2) | **pass**: 362/362 and 455/455 batches, round trip p95 179-188 ms; a 40 s recording run 240/240, p95 170 ms | live line seen within 1 s | `evals/sync1_s2.ps1`, `s2-*.txt`, `s2-WindowsDraws-*.mp4`, decision 0004 | first run |
| COST-1 (S2) | **pass**: 0 batches sent while alone (61-74 suppressed) | nothing sent with no one watching | same | first run |
| COST-2 budget (S2) | written: at most 300 batches per drawing minute per device (measured 360 at 5/s, so Phase 4 must merge batches) | budget written in S2 | decision 0004, PLAN section 7 | new |
| WIDGET-1 (S3) | **pass**: 20/20 with app closed, p50 430 ms, max 493 ms (awake, charging) | 19 of 20 within 60 s | `evals/widget1_s3.mjs`, `s3-widget1-*.json`, decision 0005 | first run |
| WIN-2 (S4) | **pass**: 5/5 visible and clickable after Win+D; control 0/5 | defined Win+D behavior holds | `evals/win2_s4.ps1`, `s4-win2-*.json`, decision 0006 | first run |
| WIN-1 (S4) | **partial**: Explorer restart pass, scale change pass; sleep, second monitor, PC restart not verified | survives all listed events | `evals/win1_s4_explorer.ps1`, `s4-win1-*.json` | first run |
| iOS build + widget (S5) | **partial**: builds in CI, app runs in simulator (screenshot), iOS registers the widget and draws it in the gallery (screenshot). Widget on the home screen **not verified** (UI test stopped after 3 attempts) | builds in CI, runs in simulator, screenshots of app and widget | workflow `s5-ios-widget`, `s5-ios-*.png`, decision 0008 | first run |
| GUEST-1 (S6) | **pass** for email code: 5/5 (same id, data kept, wrong code refused, stranger sees nothing) | guest keeps data after upgrade | `evals/guest1_s6.mjs`, `s6-guest1-*.json`, decision 0007 | first run |
| GUEST-2 (S6, info) | safe, not solved: second guest with the same email gets `email_exists`, nothing lost | Phase 3 | decision 0007 | first run |

## Phase 2 (design direction A), 2026-12-18

| ID | Result | Threshold | Evidence | Change |
|---|---|---|---|---|
| RTL-1 | **pass**: 4 screens x 2 languages x 4 window sizes lay out with no overflow, measured with the real fonts (loaded in `test/flutter_test_config.dart`); Hebrew title and first pen at the right, English at the left; undo icon mirrors in Hebrew only; invite code stays left to right inside Hebrew; the friend's tag stays on screen in both languages | every screen correct in Hebrew and English, mixed text included | `test/rtl1_a11y1_test.dart`, `test/board_test.dart`, `docs/evidence/phase-2/` | reviewer fixes: real fonts, tag and icon checks |
| A11Y-1 | **pass**: tap targets 48 (Android) and 44 (iOS), every control labeled and pressable by a screen reader, Flutter's text contrast check, WCAG pairs (black/paper 15.5, white/blue 6.6, large sign text black/red 4.4), text scale 1.3 and 2.0 at 412x915 and 320x640, reduced motion (friend lines land at once), friend tag is a live region, people dots have a spoken label | contrast, touch size, text scaling, screen reader labels on every screen | same files; mutation checks (30 px targets, reduced motion off, mirroring off) all make tests fail | reviewer fixes |
| Runs on phone | **pass**: Ben's Galaxy S25 Ultra (profile build), Hebrew and English: drawing with finger and S Pen, pens, both erasers, undo, menu, invite, line lab. Ben approved after one round of changes (thinner brush, pen pressure, two erasers). Also the Android emulator | chosen direction runs on a phone | `phone-start.png`, `android-*.png`, decision 0009 | Ben's check |
| WIDGET-1 re-run (S3 fix) | **pass**: 20/20 with the app closed, p50 490 ms, max 657 ms; log shows `widgets=1` (the fix that logs only when a widget exists) | 19 of 20 within 60 s | `docs/evidence/phase-1/s3-widget1-normal-2026-12-18T10-19-19.json` | re-run after reviewer fix |
| Runs on Windows | **pass**: release build at 480x900, 1280x800, 360x420 and 260x520, both languages | runs on Windows | `evals/shots_phase2_windows.ps1`, `win-*.png` | first run |
