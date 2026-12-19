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

## Phase 3 (foundation), 2026-12-18

All on the local Supabase stack (fresh `supabase db reset`), and the same evals run in the CI job "database tests".

| ID | Result | Threshold | Evidence | Change |
|---|---|---|---|---|
| ACCESS-1 | **pass** (29 checks): a stranger reads and writes no board, member list, page or operation; cannot upload, read or delete a photo or snapshot; cannot join the private live channel or send into it; no public file link; a member can do all of it. Plus 65 pgTAP tests (RLS on every table, privileges, anon runs no function) | non-member cannot read or write board, page, photo, snapshot, live channel | `evals/access1.mjs`, `supabase/tests/database/phase3_foundation.test.sql`, `docs/evidence/phase-3/access1-*.json` | new. Mutation: opening channel and file reads to all signed-in users fails 3 checks. Open Minor: a public channel with the same name is possible (isolated, Phase 4) |
| PLAN-1 | **pass**: 10 create requests at once on plan 1 make exactly 1 board; 30 at once on plan 3 make exactly 20; 6 joins at once on a couple board leave exactly 2 members; a user cannot give themself a plan or raise a member limit | direct API calls cannot pass any plan or member limit, two requests at once included | `evals/plan1.mjs`, `docs/evidence/phase-3/plan1-*.json` | new. Mutation: without the per-user lock, 10 at once made more than 1 board. Open: a GUEST-2 move can add boards past the plan (PLAN-2, Phase 4) |
| GUEST-1 | **pass for the email code**, 5/5: same user id, board, owner role, lines and name after linking; wrong code refused; sign-in on a second device with only a code. Also through the app's own code (4/4) and the real Windows app (1/1) | for each sign-in method | `evals/guest1.mjs`, `evals/account_client.ps1`, `evals/sign_in_app.ps1`, `docs/evidence/phase-3/guest1-*.json` | Google: built, **not verified** (no OAuth client yet). Apple: behind a flag until Gate B |
| GUEST-2 | **pass**, 5/5: linking an email that has an account is refused with `email_exists` and a clear message; the move puts the guest's own board, a friend's board membership and both lines under the account; the account's own board stays; the code works once; a refused code brings the guest back with the board untouched, and a retry works | clear path, no silent loss | `evals/guest2.mjs`, `docs/evidence/phase-3/guest2-*.json`, test_local retry test | new |
| SEC-1 | **pass** in CI (secret scan) | no secrets in repo | CI | unchanged |
| RTL-1 / A11Y-1 (new screens) | **partial**: welcome and account screens in Hebrew and English at 412x915, 320x640, 1280x800 and text scale 2.0 with no overflow; every control at least 48x48; email and code fields left to right in Hebrew. The screen-reader guideline checks of `rtl1_a11y1_test.dart` were not run on these two screens | every screen | `test/account_screens_test.dart` (32 tests) | Minor: add the two screens to the RTL-1/A11Y-1 suite in Phase 4 |

Hosted project (lryqzlblhmaixhgjjmyd): anonymous sign-ins on, manual linking on, codes 6 digits / 10 minutes, app redirect URL; read back with `supabase config diff` (no declared differences). Code-only templates refused (free plan without own SMTP). Migrations not pushed yet (after the merge of PR #13).

## Phase 4 (live board), 2026-12-19

Local stack for the sync evals (same evals in the CI job "database tests"); Ben's phone (Galaxy S25 Ultra, 120 Hz)
for PERF; the hosted project for GUEST-1 Google, the public-channel probe and a hand check of shared drawing.

| ID | Result | Threshold | Evidence | Notes |
|---|---|---|---|---|
| SYNC-1 | **pass on the local stack**: two app engines in two processes, every point arrived, p95 about 190 ms | live points arrive, p95 within the plan's limit | `evals/sync1.mjs`, `sync1-2026-12-18T19-33-28.json` | Not measured on hosted or between real devices. Ben's hand check on hosted (phone + Windows, invite code): "works well" |
| SYNC-2 | **pass**: 100 runs x 100 actions x 10 clients reach the same board | all clients equal | `test/sync2_test.dart` | Mutations in ATTEMPTS fail it |
| SYNC-3 | **pass (engine, local)**: real process kill in 4 cases, nothing lost or doubled | no lost or doubled operation | `evals/sync3.mjs`, `sync3-2026-12-18T19-45-43.json`; MUTATION file fails | Kill during the outbox write not tested; not on the phone |
| UNDO-1 | **pass**: undo only my own last operations, across devices | as plan | pgTAP `phase4_live_board`, page_state tests | Tests are the evidence |
| CLEAR-1 | **pass (local)**: clear keeps history, friends see it | as plan | pgTAP CLEAR-1, `board-screen-2026-12-19T00-22-11.json` | Text and photo after a clear not tested |
| COST-1 | **pass (local)**: alone, 0 batches and 0 hints | 0 when alone | sync1 JSON | |
| COST-2 | **pass (local)**: 283 batches per minute | at most 300 | sync1 JSON | Thin margin; not measured on hosted |
| PERF-1 | **pass on the phone**: 100% of frames within 16.7 ms, 0 dropped, 2000 lines | 95% within 16.7 ms | `perf-board-android-20261219-042149.json` | Benchmark build (demo model). Windows not measured |
| PERF-2 | **pass (demo build)**: cold start 373 / 405 / 383 ms | the plan's limit | `perf2-android-20261219-042149.json` | A signed-in start on hosted is not measured |
| PERF-3 | **pass on the phone**: 0 dropped refreshes for 10 undos and 10 erases while drawing; every window has frames; every action queued tiles | at most 2 dropped per action | same file; first design failed (ATTEMPTS) | Demo path, single-line actions. The RSS memory check cannot see the tile image chain on the phone (MUTATION file); the chain is bounded by `maxOnTop` and tested in `test/tile_layer_test.dart` |
| PLAN-2 | **pass (server and UI)**: view-only past the plan, boards from a GUEST-2 move included | as plan | pgTAP PLAN-2, widget tests | |
| GUEST-1 (Google) | **pass on Ben's phone, hosted**: guest drew, then "Continue with Google"; same user, not anonymous, Google identity, board kept | as Phase 3 | read-only hosted check (STATE) | Works only for Ben until the consent screen is published and a release SHA-1 is added |
| ACCESS-1 (hosted public channels) | **pass** after Ben switched off Realtime public access: "This project only allows private channels" | stranger cannot join a public board channel | `evals/access1_public_hosted.mjs`, `access1-public-hosted-2026-12-19T02-06-40.json` (before: `...02-02-10-FAIL.json`) | Closes the Phase 3 Minor |
| WIN-1 (sleep) | **pass** on Ben's PC: sleep and wake logged, pane visible after Win+D, Ben drew on it | pane survives | `evals/win1_s4_sleep.ps1`, `docs/evidence/phase-1/s4-win1-sleep-20261219-035621.json`; drawing after wake is Ben's own hand check | Spike S4 pane; second screen and restart in Phase 5 |

Close review (reviewer, 2026-12-19): 1 Critical (tile image chain), 2 Major (texts not repainted; hosted public
channels), 9 Minor. C1, M1, m2, m3 and the re-check Minors 1-2 (board opening with many lines; same line twice) are
fixed with tests that a mutation run showed failing without the fix. m1, m6, m7 and the tiny-board paint guard are
code fixes without tests; m4 and m5 are checked only by the phone run. Re-check (reviewer): Phase 4 can close.

## Phase 5: widget and Windows pane (2026-12-19)

| ID | Result | Threshold | Evidence | Change since previous phase |
|---|---|---|---|---|
| WIDGET-1 (push to widget, app closed) | pass, 20 of 20, p50 543 ms, max 1123 ms (push to shown) | 19 of 20 within 60 s | `evals/widget_phone.mjs`, docs/evidence/phase-5/widget-phone-2026-12-19T13-09-43.json (Ben's S25 Ultra, local stack, real FCM) | new; spike S3 was 1 widget |
| WIDGET-2 (one board per widget) | pass, 0 mixes in 20 runs on 2 widgets | 0 mixes | same run | new |
| WIDGET-1 on hosted, hand checks | pass: app closed; 10 min asleep on battery; Samsung "sleeping apps" | widget updates | Ben, 2026-12-19, Windows app draws, phone widget updates | new |
| WIDGET-PUSH (function + fake FCM + app code) | pass, incl. a cut FCM send that is pushed on the retry | all checks | `evals/widget_push.mjs`, widget-push-2026-12-19T17-29-55.json; mutations no-release, no-own-device-skip, no-gone-delete fail | new, in CI |
| ACCESS-1 (now with widget images) | pass, 0 failed | strangers read and write nothing | `evals/access1.mjs`, docs/evidence/phase-3/access1-2026-12-19T17-24-03.json | + widget image file, board_images, devices, widget_boards |
| pgTAP | pass, 205 | all | `supabase test db` | +43 widget checks |
| WIN-1 | pass by hand: start with Windows, scale 125% and back, sleep, PC restart | pane comes back where it was | Ben, 2026-12-19, installed setup | frameless pane (Phase 1 had a title bar) |
| WIN-2 (Win+D) | pass: desktop and pinned 5/5 visible, 5/5 clicks; control window hidden 20 times | as spike S4 | `evals/win2_pane.ps1`, win2-20261219-153301.json | weakness: frameless window is never hidden by Win+D, so a no-Progman mutation is not caught (ATTEMPTS) |
| WIN-PANE / WIN-TRAY / WIN-SETUP | pass 9/9, 13/13, 15/15, each with a mutation that fails | all | `evals/win_pane_check.ps1`, `win_tray_check.ps1`, `win_installer_check.ps1` | new |
| iOS widget snapshot | pass, 4 of 4 (image fills, paper when empty, newer only, clear) | all | CI s5-ios-widget run 50513415291 | design A of decision 0008 |
| Email codes (Resend) | pass: a real code arrived from codes@mail.atom-projects.com and signed Ben in | code arrives and works | Ben, 2026-12-19 | new |
| App tests | pass, 555 | all | `flutter test` | +29 |

Not verified in Phase 5: SmartScreen on a downloaded setup (unsigned; certificate is Gate B); WIN-TRAY, WIN-PANE and WIN-SETUP were not run again after the last review fixes (Loud Lines was running on Ben's PC); a real iPhone (Apple account, Gate B).

## Phase 6: admin site (2026-12-19; local stack, hosted probe and Netlify)

| ID | Result | Threshold | Evidence | Change since previous phase |
|---|---|---|---|---|
| ADMIN-1 (API, real sign-ins) | pass, 120/120: all 21 admin functions (list read from the API) refused for no token, a normal user with a second step, a one-step admin and the server key; a two-step admin passes; one audit row per logged action; audit log and admin_users cannot be changed through the API | every admin action needs the admin role and two-step sign-in, and is logged | `evals/admin1.mjs`, docs/evidence/phase-6/admin1-2026-12-19T19-23-31.json; mutation "no aal2" fails 20 checks (Lead) and 22 (reviewer) | new, in CI |
| ADMIN-FN (admin Edge Function) | pass, 20/20: refusals, sign-in ban and unban, a repeat repairs a half-done ban (checked and logged), board opens only with a report, photo link downloads | all checks | `evals/admin_function.mjs`, admin-fn-2026-12-19T19-23-29.json; mutation "ban without the database check" fails 5 | new, in CI |
| Exit: a normal user calling admin functions directly is refused | pass (ADMIN-1, pgTAP refusal list over every admin_* function, reviewer probes in SQL and through the API) | refused | as above | new |
| pgTAP | pass, 459 | all | `supabase test db` | +249 (admin core, actions, delete, blocks, stats, review fixes); mutations for each part fail it |
| Admin site | build (strict TypeScript) and 5 unit tests pass; checked by hand on the local stack: both sign-in steps with a QR setup, search, plan gift, block through the function, open a reported board with its photo, log, Hebrew and English | builds; works by hand | `apps/admin`, CI job "admin site build and test" | new. No automatic page tests |
| App tests | pass, 567; analyze and format clean; members layout and A11Y checks pass with the new buttons | all | `flutter test` | +10 (block, report, support, version) |
| SEC-1 (admin site) | `npm audit --omit=dev`: 0 issues; the bundle holds only the publishable key (reviewer) | no high issue | CI job | new |
| App screens on Ben's phone (hosted) | pass: block and report confirm steps, report reaches the admin site, contact support reaches the admin site with device info, "update needed" shows for a high minimum and goes away at 0.0.0, all logged | works by hand | Ben, 2026-12-20, S25 Ultra, evals/phone_hosted.ps1 build | new |
| ADMIN-1 hosted (stranger probe) | pass, 55/55 (2026-12-20, + blocked list closed to strangers): no token and a fresh guest refused by all 21 admin functions, the admin function and the admin tables; anyone reads min versions | refused | `evals/admin1_hosted.mjs`, docs/evidence/phase-6/admin1-hosted-2026-12-19T22-22-22.json | new |

Review (reviewer, 2026-12-19): 0 Critical, 3 Major, 7 Minor; all Major and m1-m5, m7 fixed in migration 20261220150000
and small code changes, each with a check that fails without the fix. m6 partly: see "Not verified".
Ben signed in on the live site with both steps (one verified authenticator on hosted). Not verified in Phase 6:
blocking a real person on hosted; the unblock list by hand on the phone (migration 20261220160000 is on hosted); reports from the app
carry no note or page (the server accepts both).
