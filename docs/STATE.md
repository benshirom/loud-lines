# STATE (read this first)

## Now: Phase 6 (admin site) started 2026-12-19, branch phase-6/admin-site (from main 1cb50e1)
- Plan: docs/plans/phase-6.md, approved by Ben 2026-12-19 (Netlify, plain TypeScript site, block a person as assumed).
  Design: decision 0016. Done: step 1, step 2 (migration 20261220100000 admin core), step 3 (migration
  20261220110000 admin actions, reports, tickets, consent, min version, plan end dates), step 4 (migration
  20261220120000 admin_delete_user + shared remove_account; Edge Function supabase/functions/admin: ban, unban,
  open board with photo links; evals/admin_function.mjs ADMIN-FN 20/20, in CI). Local only; pgTAP 391 PASS.
  Step 5 done (migration 20261220130000 blocks; pgTAP 423 PASS). TOTP on in the local config (stack restarted).
  Step 6 done: evals/admin1.mjs ADMIN-1 (now 115/115, 20 functions), in CI. Steps 7, 8, 9 done: apps/admin site
  (all six pages, checked by hand on the local stack), admin_system_stats. Local test admin: site-admin@example.test
  (local stack only). Step 10 done (app: block, report, contact support, update page; app tests 565).
  Step 12: reviewer 0 Critical / 3 Major / 7 Minor, all Major fixed in migration 20261220150000 (pgTAP 454,
  ADMIN-1 120/120, ADMIN-FN 20/20); EVAL_REPORT "Phase 6" written. No reviewer re-check of the fixes yet.
  Step 11 done with Ben's OK: 6 migrations on hosted (list matches), admin function deployed, hosted probe
  evals/admin1_hosted.mjs 53/53, site live at https://ll-admin-d5d82c4f.netlify.app, Ben is the only admin.
  Ben signed in with both steps (2026-12-19) and checked the new app screens on his phone against hosted:
  all work (2026-12-20). CI 7/7 on PR #18. NEXT FOR BEN: merge PR #18. Then Phase 7 (Gate C).
  2026-12-20: "people you blocked" list with unblock on the account page (migration 20261220160000, pgTAP 459,
  app tests 567). Pushed to hosted with Ben's OK (list matches; hosted probe 55/55); app reinstalled on Ben's phone.
  Open: app reports have no note or page.
- Phase 5 done and merged (PR #17). Plan and results: docs/plans/phase-5.md. Evals: docs/EVAL_REPORT.md "Phase 5".

## Hosted project (lryqzlblhmaixhgjjmyd) as of 2026-12-19
- Migrations up to 20261219130000 (widget_images, release_board_push, unregister_device). Function board-image deployed.
- Secret FCM_SERVICE_ACCOUNT: plain compact JSON (a quoted string broke it once, see ATTEMPTS).
- Auth email: Resend SMTP, sender codes@mail.atom-projects.com, code-only templates (supabase/hosted/supabase/config.jsonc,
  `evals/email_smtp.ps1` diff / -Push; key in C:\dev\secrets\resend-smtp-key.txt). Real sign-in by code works.

## Open items carried to later phases
- Gate B (money): code-signing certificate for the Windows setup (SmartScreen warning today); Apple account for a real
  iPhone widget and iOS push. Gate C (other people) not passed: no one but Ben uses the hosted project.
- Not re-run after the last review fixes (Loud Lines was running on Ben's PC): evals/win_pane_check.ps1,
  win_tray_check.ps1, win_installer_check.ps1. Run them with Loud Lines closed (installer check from the terminal panel).
- No reviewer re-check after the Phase 5 review fixes (weekly usage limit until 2026-12-24 14:00).
- WIN-2 weakness: a frameless window is never hidden by Win+D, so the check cannot catch a lost desktop attachment.
- Explorer restart not repeated on the frameless pane. SETUP.md from the cloud email session never reached the repo
  (docs/setup/email-resend.md replaces it).
- Docker Desktop must be started by Ben from the Start menu (started from the agent it crashes on AppData access).

----- Phase 5 working log below -----
PHASE 5 EXIT MET 2026-12-19 (WIDGET-1, WIDGET-2, WIN-1, WIN-2, Ben's phone and PC). Left: PR #17 ready + merge with Ben's OK.
Phase: 5 (widget and Windows pane), started 2026-12-19 on branch phase-5/widget-pane (from main 75c4633).
Plan: docs/plans/phase-5.md (Ben approved it 2026-12-19). Design: decision 0015 (widget update path).
Done: step 1 (decision 0015), step 2 (migration 20261219110000: devices, widget_boards, board_images; pgTAP 198),
step 3 (Edge Function supabase/functions/board-image; evals/widget_push.mjs with a fake FCM, 12/12; added to CI).
Mutation runs for steps 2 and 3 each fail their checks.
Step 8 built 2026-12-19: tray icon and menu, start with Windows (opt-in), close hides to the tray; evals/win_tray_check.ps1
PASS 13/13 with a mutation run. Not verified by hand: menu by right click, real start at sign-in, Explorer restart.
Step 9: WIN-2 PASS on the real pane (evals/win2_pane.ps1), with a new control window; WIN-1 (restart, sleep, scale, Explorer)
still needs Ben at the PC. Note: never ship a build made with LL_TEST_HOOKS (win2_pane builds Profile with it).
Step 10 built: Windows setup (installer/windows/build_installer.ps1 -> installer/windows/out/LoudLinesSetup.exe, per user,
no admin); evals/win_installer_check.ps1 PASS 15/15, run from the terminal panel (outside the app sandbox), leaves it
uninstalled. SmartScreen not checked (unsigned; certificate is Gate B).
Step 11 pushed (5876802): iOS widget reads the last image from the App Group folder (BoardWidgetView.swift shared with the
app; AppDelegate saves on the widget channel, clears on sign-out); RunnerTests snapshot pixel checks in s5-ios-widget.
Result of that CI run: see docs/plans/phase-5.md row 11. Real iPhone needs the Apple account (Gate B).
NEXT (Ben): WIDGET on hosted with a hosted phone build by cable (evals/phone_hosted.ps1), then battery/sleep and Samsung
sleeping apps; WIN-1 by hand (PC restart, sleep, scale, Explorer restart); try installer\windows\out\LoudLinesSetup.exe.
Then step 13 (reviewer, EVAL_REPORT, PR).
Hosted push works end to end (2026-12-19, Ben): Windows app draws, phone widget updates with the app closed (after fixing
the FCM secret format, see ATTEMPTS).
Battery and sleep (Ben, 2026-12-19, hosted): phone unplugged, screen off 10 min, drew on Windows; widget showed it at once
when the screen came on. PASS.
Samsung sleeping apps (Ben, 2026-12-19, hosted): Loud Lines added to "sleeping apps", drew on Windows, the widget still
updated. PASS. Ben took it out of the list afterwards.
WIN-1 by hand (Ben, 2026-12-19, installed setup, frameless pane): start with Windows, scale change 125% and back,
sleep and wake, PC restart: "everything was fine" (Ben). Hand check, no measured log.
Email codes: hosted auth now sends through Resend SMTP (codes@mail.atom-projects.com) with code-only templates (pushed
2026-12-19 with Ben's OK; config diff clean). Real sign-in by email code: PASS (Ben, 2026-12-19 19:22: code from codes@mail.atom-projects.com, signed in). SETUP.md never reached the repo;
docs/setup/email-resend.md replaces it.
Review (reviewer, 2026-12-19): 0 Critical, 3 Major, 7 Minor. M1 and M2 fixed (ca80f69 and next); M3 done (iOS CI pass, ACCESS-1 covers widget
images); all 7 Minors fixed (Minor 1 = migration 20261219130000 unregister_device and Minor 6 = fcm.ts: both on hosted 2026-12-19
with Ben's OK; stranger probe 401). No reviewer re-check run (weekly usage). Migration 20261219120000 and the new board-image are on hosted (2026-12-19, Ben's OK; dry run listed only that
migration; stranger probe: release_board_push 401, function 401).
Step 12 done 2026-12-19 with Ben's OK: hosted has migration 20261219110000, board-image function and the FCM_SERVICE_ACCOUNT
secret (stranger probe: all refused). A real hosted push to a phone is not verified yet (needs a hosted build by cable;
then battery/sleep and Samsung sleeping-apps checks with Ben). Note: pushed before the PR merge, so this migration is
now frozen: any change needs a new migration.
Step 4 done in Dart (lib/widget, wired in app.dart; app tests 551; WIDGET-PUSH now also runs the app code end to end).
Step 5 built (2026-12-19): Android widget per board (WidgetStore, BoardWidget, native WidgetConfigActivity with
"hide on home screen", BoardMessagingService with host check, MainActivity channel); Dart sends the board list,
server address, clears widgets on sign-out, opens the board a widget was tapped for, refreshes widget images on start
and resume. Debug APK builds (C:\dev\tools\build-android.ps1, exit 0); app tests 551. NOT run on a phone: no device
was connected. evals/widget1_s3.mjs is the old spike format and no longer matches the service (new WIDGET-1 eval: step 6).
Step 7 built: Windows pane frameless, saved place, own size on scale change, single instance; evals/win_pane_check.ps1
PASS 9/9. Phone checks run on the LOCAL stack (evals/phone_local.ps1: debug build, adb reverse 54321; debug-only
cleartext to 127.0.0.1) with real FCM (evals/serve_functions_fcm.ps1 reads C:\dev\secrets\firebase-admin.json).
Step 6 (2026-12-19, Ben's phone, local stack, real FCM): WIDGET-1 PASS 20/20 (p50 543 ms push to shown, app closed)
and WIDGET-2 PASS (evals/widget_phone.mjs). Found by Ben first: Android does not finish painting the widget image in
the background (fixed: paint while in front, send later). Guests have 1 board (plan rule): the test's second board is
owned by a script friend. Open: Samsung sleeping apps, sleeping phone on battery, Ben's look at both widgets.
Was: Next: step 6 needs Ben's phone on USB (two widgets on two boards, WIDGET-1 full chain, Samsung sleeping apps, battery);
step 7 (Windows pane) can go on without Ben.
Draft PR #17.
Note: evals/widget_push.mjs stops the stack's edge runtime; `supabase start --workdir .` brings it back.
Phase 4 is merged (PR #16). The iOS simulator check passed on attempt 3 (run 50480837229, docs/ATTEMPTS.md).
Python is not installed on this PC (only the Store shortcut): use node or PowerShell for scripts (Ben: may install).

----- Phase 4 record below -----
Phase: 4 (live board), done and merged (PR #16). Plan: docs/plans/phase-4.md.
Design: decision 0011 (operations, undo, clear, snapshots, view-only boards, invites, page_seq); 0013 (screens).

## Start here (next session)
- Read this file, docs/ATTEMPTS.md (Phase 4 rows at the end), docs/plans/phase-4.md, decisions 0011, 0012, 0013,
  and 0003 (tiles), 0004 (live transport), 0009 (line style).
- Talk to Ben in plain, easy Hebrew from the first note, also mid-session and in task-list steps (he asked four times).
- Ben checked on his phone by hand on 2026-12-19 (S Pen width, new screens): "looks great". Phone only: the Windows app was not checked by hand. Ben saw that the home widget does not show the board: expected, the installed widget is the S3 spike and the app does not feed it yet (Phase 5). Windows hand check (2026-12-19): works; Ben found the line a bit thick there (mouse; width from speed, full base width). Fixed: a mouse line stores an even pressure of 0.5 (mousePressure in board_view.dart), so it gets the pen width (0.7) and friends see the same line. He expects edge cases
  to cover later; the known ones are listed under "Step 8 edge cases" below.
- Step 12 done early, 2026-12-19, with Ben's OK ("run freely"): hosted had 0 users and 0 operations (read-only
  check), then `db push` applied 20261218110000, 20261218120000 and 20261219100000 (google_sign_in on). Hosted
  advisors: only expected WARNs (security definer RPCs for signed-in users, anonymous guests), no errors.
- GUEST-1 for Google PASSED on Ben's phone (hosted, 2026-12-19): guest drew, then "Continue with Google" on the
  account page; hosted read-only check: 1 user, not anonymous, 1 Google identity, 1 board, 1 operation (same user,
  board kept). Found and fixed on the phone first: the keyboard did not open in sign fields; no Google on the
  sign-in step (commit 594c7b4). Ben: Google sign-in was fast, but picking the Google account "was not
  comfortable" (to ask what exactly before Gate C).
- Phase 4 close review (reviewer, 2026-12-19): 1 Critical, 2 Major, 9 Minor. Fixed: C1 tile image chain (maxOnTop),
  M1 texts not repainted, m1, m5, m6, m7, m8. M2: Ben switched off hosted Realtime "allow public access";
  evals/access1_public_hosted.mjs now PASSES ("This project only allows private channels",
  access1-public-hosted-2026-12-19T02-06-40.json). Phone PERF after the fixes (perf-board-android-20261219-041006):
  PERF-1 100% within 16.7 ms, PERF-3 0 dropped for 10 undos and 10 erases with frames in every window. The RSS
  memory check cannot see the C1 chain on the phone (mutation run also flat), so C1 on the phone is not verified
  beyond the unit test. Minors m2, m3, m4, m9 fixed too (2026-12-19): order swaps redraw only moved lines, a clear or
  board switch draws at once, PERF-3 checks every action reached the tiles, EVAL_REPORT has a Phase 4 section.
  Last phone run perf-board-android-20261219-042149: PERF-1/2/3 pass. Google works only for Ben until the consent
  screen is published and a release SHA-1 is added (before Gate C).
- Phase 4 close re-check (reviewer, 2026-12-19): no Critical, no Major; verdict "Phase 4 can close". Its Minors 1-5 fixed
  the same day (board open with many lines drawn at once; same line twice; tiny board paints no tiles; hosted probe
  needs PrivateOnly; report wording). App tests 542, last phone run perf-board-android-20261219-125450: PERF-1/3 pass.
  Phase 4 is done; merging PR #16 is Ben's call (with the parent session).
- Shared drawing on real devices, hosted project (2026-12-19): Ben's phone (Google user) and Windows app (guest,
  joined by invite code; evals/windows_hosted.ps1). Ben: "works well". A hand check, not a measured SYNC-1 run.
- Was next: Google sign-in on Ben's phone against the hosted project (`evals/phone_hosted.ps1`, from the terminal
  panel; needs the phone on USB), then step 13 (close review, which also reviews steps 8 and 11).
- Done step 8 (2026-12-19, decision 0014): BoardView paints finished lines and photos from a tiled baked layer
  (lib/board/tile_layer.dart: 8 x 13 tiles, new lines drawn on top at once, other changes rebuild only touched tiles,
  2 per frame, toImageSync); live lines in their own layer; pen base width 0.7 of the style. On Ben's phone
  (evals/perf_board_android.ps1, run from the terminal panel): PERF-1 100% of frames within 16.7 ms, 0 dropped;
  PERF-3 0 dropped refreshes for 10 undos and 10 erases while drawing; PERF-2 cold start 491 ms (demo build). The
  first try (async toImage, vectors while waiting) failed PERF-3 (10 dropped), see ATTEMPTS. App tests 533,
  BOARD-SCREEN 3/3. Not verified: a real S Pen on the new width; tiles on Windows; a signed-in cold start.
- Step 11 is done (decision 0013 "Step 11":
  no line lab or demo friend items in the real app; real names in the drawing tag and people dots; app tests 526). Step 12 (hosted migrations, now two: 20261218110000 and
  20261218120000) was planned for after the merge; it was done early on 2026-12-19 (see the top). Steps 6, 7, 9, 10 and 11 are done (9 without PERF-2 on the phone).
- Done step 10 (screens, decision 0013, 2026-12-18): board list with plan limits and view-only state (replaces "last
  joined or new"; the remembered board still opens offline per user); invite with a real code (current_invite reuses my
  open code; New code revokes), link and share sheet; join by code or link; members with leave and remove; earlier pages
  read-only; text and photo on the board (photos cleaned to PNG without metadata, at most 1600 px, in board-files);
  line style saved on the profile; undo greyed out; export as a file. The app re-checks the open board (removed,
  deleted, view-only) after refusals, the list, resume and every minute. Screens by 3 builder packets (they had to work
  in the main checkout: the builder worktree starts from an old commit). Checks: analyze clean, app tests 523 (RTL-1
  and A11Y-1 cover board list, join, members, history, invite), pgTAP 159, BOARD-SCREEN 3/3 (test_stack: invite, join,
  full board, members, remove with a refused line, leave, history, line style, text erase and undo, photo upload and
  download), ACCESS-1 and BOARD-1 pass. Sixth reviewer: 0 Critical, 6 Major, ~15 Minor; all Major fixed.
  Not verified: a running app window or phone; share sheet and export on phones; iOS camera; image_picker on Windows.
- Done step 9 (snapshots): engine opens from the newest snapshot and writes one every 500 operations; snapshots keep
  erased-item markers; the first concurrent partial erase decides; server refuses undo across a snapshot
  (undo_too_old). Decision 0011 "Snapshots in the app". pgTAP 147, app tests 187, SYNC-2 with snapshots 100/100.
  Fifth reviewer (snapshots): 0 Critical, 4 Major (double points, fold wiped undo, broken snapshot broke the page,
  whole-page fetch on open), 5 Minor; all Major fixed.
- Done (end of steps 6 and 7, decision 0012): BoardModel has a synced mode (attach a LiveSession); app.dart opens
  "my board" on sign-in (lib/sync/board_opener.dart: last joined board, or a new one); outbox in the app support
  folder (path_provider). Tests: test/board_sync_test.dart; test_stack/board_stack_test.dart end to end on the local
  stack via evals/board_screen.mjs (in CI; erase, undo and clear reach the friend live, no polling). Fourth reviewer:
  2 Critical, 4 Major, 5 Minor; all Critical and Major fixed (decision 0012 "Review fixes"). Not verified in a running
  app window or on a phone.
- Done in step 7 (local stack): lib/sync/live_points.dart (batcher, friends' live ink), live_channel.dart (LiveLink,
  private channel), live_session.dart (wiring); evals/sync1.mjs runs tool/sync1_pair.dart (two devices).
- Done in step 6: apps/client/lib/sync/supabase_op_server.dart and file_outbox.dart; evals/sync3.mjs runs
  apps/client/tool/sync3_device.dart as a real process, kills it hard and reopens it (4 cases: offline with erase and
  undo, lost answers, board cleared meanwhile, app started offline). In CI too (database job installs Flutter for it).
- Second reviewer (sync engine): 1 Critical (unknown server errors deleted queued lines), 3 Major (save timing, a line
  undone offline came back after a clear, no drawing when starting offline), 4 Minor. All fixed with tests
  (test/sync_engine_test.dart, adapter tests with a local HTTP server); decision 0011 updated.
- The engine is in apps/client/lib/sync: board_op.dart (operations and JSON), page_state.dart (what is visible;
  depends only on the set of operations), sync_engine.dart (outbox, send in order, catch-up by page_seq, page
  switch after a clear that re-homes my unsent lines after checking the old page). Tests: test/page_state_test.dart,
  test/sync2_test.dart (SYNC-2), fake server in test/support/fake_op_server.dart. The board screen uses the engine
  in synced mode (signed in to a server); the demo path stays for screenshots and widget tests.
- Server rules (supabase/migrations/20261218110000_live_board.sql): see decision 0011. Key points: page_seq per
  page with no gaps; resent id -> 23505/409; closed page -> page_closed; undo only own; clear_page returns the live
  page; save_snapshot only for the live page; join_board returns {status}; remove_member revokes all open invites;
  editable boards = owner pick, then most recently used (pick_editable_board); can_write_board for the UI.
- Local stack: `C:\dev\tools\supabase\supabase.exe start --workdir .`; `db reset`; `test db` (143 tests).
  Evals: access1, plan1, board1, guest1/guest2 `--runs 2`. Keep runs small (sign-in limit).
- Hosted project: all Phase 4 migrations pushed on 2026-12-19 (hosted was empty: 0 users, 0 operations).

Done this session (2026-12-18), with evidence:
- docs/plans/phase-4.md and decision 0011. Branch phase-4/live-board, 3 local commits, not pushed.
- Migration 20261218110000_live_board.sql and 78 new pgTAP tests (143 total pass). evals/board1.mjs (in CI): joins,
  clears, join tries and inserts at the same moment; resent operation; page_seq with no gaps; no deadlock.
- Reviewer on the server change: 1 Critical (removed member could rejoin), 4 Major (upgrade across kinds, snapshot
  of history, page_seq hole, user picks the editable board), 4 Minor. All Critical and Major fixed with tests and
  mutation runs; Minors fixed or written below.
- Client engine and SYNC-2: 100 runs x 100 actions x 10 devices with lost requests and answers, offline, app kills
  and clears: 100/100 identical, no line lost or doubled. Mutation runs make it fail. All 131 app tests pass.
- ACCESS-1, PLAN-1, BOARD-1 re-run after the fixes: pass (docs/evidence/phase-4/).

- SYNC-3 (engine level): 2/2 runs of 4 cases pass after the fixes (5/5 of 3 cases before); a mutation (outbox never written) fails 5 checks. Found on the
  way: the Dart client sorts descending by default (fixed).

- SYNC-1, COST-1, COST-2 on the local stack (after the third reviewer's fixes): all points live, p95 190 ms; finished
  lines through the hint p95 240 ms; 283 messages per drawing minute with hints inside the batches; alone 0; no live
  copy left after landing. Mutations (send when alone; hints ignored) fail it. In CI (30 s run).
- Third reviewer (live channel): 0 Critical, 5 Major, 6 Minor; all Major fixed (decision 0004 "Phase 4 review fixes").

Not verified (open): SYNC-1 on the hosted project and on real devices; CI on PR #16 for the newest commit (SYNC-3 in CI is new). The synced board in a running app window and on a phone. Everything from the Phase 3 list below.

Next 3 steps:
1. Google sign-in on the phone (hosted build, evals/phone_hosted.ps1), then step 13 close review, then merge PR #16.

Ben's open items, added to this session on 2026-12-19 (his list items 1, 3, 4, 6):
1. Google sign-in. 2026-12-19, done with Ben in Chrome: consent screen (External, Testing, Ben as test user), web client (redirect to the hosted callback) and Android client (debug key SHA-1 F0:1F...D8:CE); Ben set the Supabase Google provider (Client IDs: web, then Android). Migration 20261219100000 turns the flag on (local, pgTAP 162). The web client secret showed up once in a page read by Claude (never written or sent anywhere); Ben decided on 2026-12-19 not to rotate it, so it is off the open list. Was: Ben: steps 1-3 of docs/setup/google-sign-in.md (Google Cloud OAuth consent screen, Web and
   Android client IDs, Supabase Google provider). Claude after "the Google clients exist": feature flag migration,
   build with the web client id, GUEST-1 for Google on Ben's phone.
2. Real shared drawing with a second device or person.
   - Now, free: Ben's phone and PC on the local stack. Claude: a debug/profile network rule that allows plain http to
     localhost only, adb reverse tcp:54321, phone and Windows builds with the local URL. Ben: sign in on both (codes
     in local Mailpit), invite the phone from the PC, draw on both, report.
   - A second person needs the hosted project: after the PR #16 merge and step 12 (hosted migrations), and item 4
     for sign-in emails. Gate C applies before anyone else uses it.
3. Windows sleep test (WIN-1, spike S4 pane). PASSED 2026-12-19 (evals/win1_s4_sleep.ps1, decision 0006): sleep and
   wake logged, pane visible after Win+D, Ben drew on it. Still open for WIN-1: second screen, PC restart (Phase 5). Was: Ben: put the PC to sleep and wake it with the pane open, then press
   Win+D and draw on it; Claude reads the pane's log (wake-up code has never run). Second screen: only if Ben has
   one (his PC has one 3440x1440 screen). PC restart needs "start with Windows", which is Phase 5 work.
4. Email provider for sign-in codes (SMTP for the hosted project), needed before Gate C. Ben: says whether he owns
   a domain and creates the account (Claude never creates accounts). A paid plan goes through Gate B; prices are
   checked when choosing [verify].

Step 8 edge cases (not measured yet; decide in step 13 which need a test before Gate C):
- turning the phone or resizing the Windows pane draws all 104 tiles in one frame (one long frame);
- a clear, a big erase or a friend's change across many tiles shows old tiles for several frames (2 per frame);
- a very long line or a big photo touches many tiles at once;
- pages with far more than 2,000 lines; a big Windows pane on a 4K screen (memory, tile edges by eye);
- the S Pen's eraser end (inverted stylus) and palm touches while the pen draws;
- tile images after the app comes back from the background or a low-memory event;
- a signed-in cold start that opens a remembered board (PERF-2 measured only the demo build).

Open Critical / Major / Minor: Critical 0, Major 0. Minor (Phase 4):
- snapshot markers of erased lines are never pruned (8 MB cap after very many erases; clear resets);
- a device far behind replays the backlog instead of loading a newer snapshot;
- a refused clear may read as "needs a connection" (decision 0012); (undo greyed out: done in step 10);
- broadcast has no server-checked sender: a member can pose as another member in the live preview only;
- latency is measured when the data arrives, not when it is painted (one frame missing);
- a permanent server error not on the refusal list blocks the outbox head forever (needs an attempt count and a
  message before Gate C);
- SYNC-3 does not kill during the outbox write (temp file + rename is argued, not measured);
- snapshot growth: clear, one line, 8 MB snapshot, repeated; needs a daily limit before Gate C;
- a removed member may still receive live broadcasts until the channel re-checks (step 7);
- the join-try lock is not proven by a mutation run (kept as a defense);
- access1.mjs does not yet probe snapshots and invites over HTTP (pgTAP covers them);
- step 10 Minors (sixth reviewer): no app test signs in (the synced app wiring is tested through BoardModel and
  test_stack, and the demo path); text/photo inside a snapshot and moved after a clear not tested; PageViewScreen not
  in RTL-1/A11Y-1; a failed history page open shows no message; photo errors do not say "wrong type" or "too big";
  "no room of this kind" also shown for the total cap; a line under the finger when the board turns view-only stays
  half-drawn at friends; history page models are not disposed; unsent lines of another board wait until it is opened
  again (lost if I leave it); line style offline pick is overwritten by the server at the next online sign-in, and
  carries over to the next person offline; the list's row label for screen readers leaves out "yours"; the photo path
  check allows ".." (same host only); a narrow sign-out race inside attach; invite links do not open the app (Gate B);
  the end-to-end test flake fix is shown by 3 runs only;
- plus the Phase 3 list below.

----- Phase 3 record below -----
Phase: 3 (foundation), merged (PR #13, squash ee35b24; state PR #14). Plan: docs/plans/phase-3.md.
Open before Phase 3 is fully closed: Google sign-in verification (Ben's OAuth clients). Phase 4 can start.

## Start here (next session)
- Read this file, docs/ATTEMPTS.md, docs/PLAN.md section 11 "Phase 4", decisions 0003 (drawing, tiles),
  0004 (live transport), 0009 (look, incl. the line style switch), 0010 (schema, auth, open points).
- Phase 4 builds the live board on the real schema: operations (table exists, insert-only, seq = server order),
  pages (one live page; "clear" closes it), the private channel `board:<id>`, files in bucket `board-files/<board id>/`.
  Write a phase plan in docs/plans/phase-4.md first, like phase-3.md.
- Today the app is the Phase 2 demo with fake data, unless built with
  `--dart-define=LL_SUPABASE_URL=... --dart-define=LL_SUPABASE_KEY=<publishable key>`; then it shows the
  welcome page and real sign-in (AccountService). The board itself is still fake (BoardModel).
- Local stack: `C:\dev\tools\supabase\supabase.exe start --workdir .` (repo root); `db reset` applies the
  migrations; `test db` runs pgTAP. Evals: `node evals/access1.mjs`, `plan1.mjs`, `guest1.mjs --runs 5`,
  `guest2.mjs --runs 5`; app against the stack: `pwsh evals/account_client.ps1`, Windows end-to-end:
  `pwsh evals/sign_in_app.ps1`. Auth allows about 30 sign-ins per 5 minutes per IP: keep runs small.
- Hosted project lryqzlblhmaixhgjjmyd: migrations go with `supabase db push --remote=lryqzlblhmaixhgjjmyd`
  (password from C:\dev\secrets via the SUPABASE_DB_PASSWORD variable, never printed), only after merge;
  auth settings only through supabase/hosted (a full `config push` would also change MFA, pooler, site URL).
- New migrations only; never edit the five that are on the hosted project.
- Google setup for Ben: docs/setup/google-sign-in.md.
Phase 2 is merged (PR #12, squash 8ec61b1).

Done, with evidence links:
- Migrations (supabase/migrations/2026121810*): profiles, boards, members, pages, operations, plans and limits,
  live channel and file policies, feature flags, account deletion and export, GUEST-2 move, nightly guest clean-up.
  RLS on every table; least-privilege grants. Decision 0010.
- Checks on the local stack: 65 pgTAP tests; ACCESS-1, PLAN-1 pass; GUEST-1 5/5 and GUEST-2 5/5
  (docs/EVAL_REPORT.md Phase 3, docs/evidence/phase-3/). Mutation runs make each eval fail.
- CI job "database tests" runs all of it on every PR.
- App: AccountService (guest, email code, linking, GUEST-2 move with retry and guest restore, Google native,
  Apple behind a flag), welcome and account screens (builder), error reports without personal text (Sentry, off
  without a DSN). Through the app's code against the local stack 4/4; real Windows app end-to-end 1/1.
- Hosted project: the 5 migrations pushed after the merge (`supabase migration list` matches; anon reads only the
  feature flags, boards and plans refused with 401). Auth: anonymous sign-ins on, manual linking on, 6-digit codes for 10 minutes, app redirect URL.
  Read back with `supabase config diff`. Old values for rollback: anon off, manual linking off, otp 8 digits /
  3600 s, no redirect URL (supabase/hosted/supabase/config.jsonc).
- Reviewer: 0 Critical, 2 Major (GUEST-2 stranding, weak clean-up test), 9 Minor. Both Major fixed;
  Minors fixed or written below and in decision 0010. Learning note: docs/learning/phase-3.he.md.

In progress: nothing running.

Blocked, and by what:
- Google sign-in verification: needs Ben to create OAuth clients (web, Android with debug and release SHA-1,
  iOS) in the Google Cloud project behind Firebase "loud-lines-app"; then set the hosted Google provider and
  turn on the `google_sign_in` flag.
- Code-only emails on the hosted project: need an SMTP provider (may cost: Gate B; before Gate C anyway).

Not verified (open):
- Google sign-in end to end; Apple (Gate B). Real error report sending (no Sentry DSN; creating one is Ben's call).
- Android and iOS builds with the new plugins: CI only; not run on Ben's phone.
- WIN-1: sleep, second monitor, PC restart. S5 widget on a real iPhone (Gate B). iOS store icon alpha (Phase 7).

Next 3 steps:
1. Ben: Google OAuth clients (steps in docs/setup/google-sign-in.md), then verify GUEST-1 for Google on his phone.
2. Phase 4: the live board on the real schema (operations, outbox, live channel; PLAN-2 incl. boards from moves);
   save each person's chosen line style on the server (style switch added 2026-12-18, decision 0009).
3. SMTP provider for code-only emails on the hosted project (Gate B if it costs), before Gate C.

Open Critical / Major / Minor:
- Critical 0, Major 0.
- Minor (Phase 3):
  - public live channels with a board's name are possible (isolated, no leak): turn off public access in Phase 4;
  - welcome and account screens not yet in the RTL-1/A11Y-1 screen-reader suite;
  - SignField has no paste menu on touch (Ctrl+V works); check on the phone;
  - in the Windows end-to-end test, `showKeyboard` did not focus the code field (a tap does); check keyboard
    focus and TalkBack activation on the code field;
  - if the app is killed between the account sign-in and the move, the guest session is not kept;
  - code guessing: no per-code attempt limit; add captcha or tighter limits before Gate C;
  - export copies all data to the clipboard: fixed in Phase 4 step 10 (a file; Downloads on Windows, share sheet on phones).
- Minor (Phase 1, still open): remove the S4 test-only channel methods before Phase 5; limit the S3 push URL
  to the storage host; revoke the Firebase service account key if not needed until Phase 5.
- Notes: local Supabase stack for the main project is running (`supabase stop --workdir .` to stop).

----- Phase 2 record below -----
Phase: 2 (design direction) done; exit met. Next: Phase 3 (foundation).
Ben chose direction A "sign painter" (decision 0009) and approved it on his phone on 2026-12-18.
Branch phase-2/direction-a, PR #12.

Done, with evidence links:
- Tokens, type (Karantina + Rubik, OFL, downloaded with Ben's OK), own components and icons, motion rules,
  app icon (Android adaptive, Windows, iOS), paper launch screens. lib/design, decision 0009.
- Line personalities (brush, fine liner, marker); the friend's line plays in with ink drop and tag; line lab.
- Screens with fake data: board (empty, two people), invite, line lab, menu; Hebrew and English.
- RTL-1 and A11Y-1 pass (83 tests with real fonts, mutation checks). docs/EVAL_REPORT.md Phase 2.
- Runs on Windows (release, 4 window sizes) and on Ben's Galaxy S25 Ultra (profile build). Ben approved.
- Ben's phone feedback applied: thinner brush, S Pen width from real pressure, two erasers (part / whole line).
- Ben keeps the sign texts "פשוט לצייר" and "תביאו מישהו לצייר".
- WIDGET-1 re-run with the S3 fix on Ben's phone: 20/20, p50 490 ms, widgets=1 logged.
- Reviewer: 0 Critical, 2 Major, 12 Minor, all fixed. Learning note: docs/learning/phase-2.he.md.

In progress: nothing. PR #12 waits for its required checks (build android, build windows), then merge.
Ben's phone is no longer needed and may be unplugged (all phone checks for Phase 2 are done).
Phase 3 continues in a new session (Ben's request, 2026-12-18).

Blocked, and by what: nothing.

Not verified (open):
- WIN-1: sleep (Ben will test), second monitor, PC restart. S5 widget on a real iPhone (Gate B).
- iOS store icon has an alpha channel (fix before Phase 7).

Next 3 steps:
1. When build android and build windows pass on PR #12, squash-merge it (Ben approved the merge).
2. Phase 3 foundation: database, RLS, migrations, local database; guest entry, email code, Google sign-in
   (decision 0007 open points: GUEST-2 path, otp_expiry, code-only templates, anonymous sign-ins on hosted).
3. Phase 4: remove the fake friend, demo menu items and line lab when real boards arrive.

Open Critical / Major / Minor:
- Critical 0, Major 0. Minor: the Phase 1 list below still applies.

----- Phase 1 record below -----
Phase 1 record:

Done, with evidence links (each spike on its own branch and PR; decisions 0003-0008; EVAL_REPORT.md Phase 1):
- S1 drawing (PR #5): PERF-1 PASS with a baked image layer (phone 118.6-118.9 fps, 100% within 16.7 ms).
  Vector paths fail (44 fps). Undo rebuild freezes 75-83 ms -> new PERF-3 and tiles in Phase 4.
- S2 sync (PR #6): SYNC-1 PASS (all batches arrived, round trip p95 170-188 ms), COST-1 PASS (0 sent alone).
  Recording: s2-WindowsDraws-*.mp4. Cost 360k-546k messages per pair per month; COST-2 budget 300/min.
- S3 Android widget (PR #7): WIDGET-1 PASS 20/20 with the app closed, p50 430 ms (awake, charging).
- S4 Windows pane (PR #8): WIN-2 PASS 5/5 after Win+D. WIN-1 partial (Explorer restart, scale change pass).
- S5 iOS (PR #9): builds in CI, runs in simulator, widget registered and drawn by iOS in the gallery.
  Widget on the home screen not verified (UI test stopped after 3 attempts; snapshot test chosen).
- S6 guest (PR #10): GUEST-1 PASS 5/5 with email code on a local stack. Hosted Supabase not changed.
- Reviewer: 0 Critical, 3 Major (all fixed), 10 Minor (fixed or written below).
- Plan changes from the spikes: this branch (phase-1/gate-a), PLAN.md sections 4, 5, 7, 10.

In progress: nothing.

Blocked, and by what:
- Phase 2: Ben's choice of direction.

Not verified (open):
- WIN-1: sleep, second monitor, PC restart (Ben will test sleep later).
- S3 fix (log "shown" only when a widget exists) builds, not re-run on the phone.
- S5 widget placed on a home screen (needs a real iPhone, Gate B).
- Supabase Pro peak limit; whether received messages count toward 100/s.

Next 3 steps (after Gate A):
1. Ben picks a direction; then tokens, fonts, own components, line prototype (PLAN section 8).
2. Phase 2 exit: chosen direction runs on phone and Windows with fake data; RTL-1, A11Y-1.
3. Re-run WIDGET-1 once with the S3 fix on Ben's phone.

Open Critical / Major / Minor:
- Critical 0, Major 0.
- Minor:
  - remove the S4 test-only channel methods before Phase 5;
  - limit the S3 push URL to the storage host;
  - shorten otp_expiry and make all email templates code-only (Phase 3);
  - revoke the Firebase service account key if it is not needed until Phase 5.
- Notes:
  - Ben's display may still be at 150% scale.
  - Local S6 stack stopped.
  - Android emulator emulator-5554 left running.

----- Phase 0 record below -----
Phase: 0 (preparation)

Done, with evidence links:
- Plan in docs/PLAN.md. Project at C:\dev\loud-lines (decision 0001).
- Tools: Git, GitHub CLI, Flutter 3.50.3, Supabase CLI 3.7.0, gitleaks, VS Build Tools 2026,
  Android Studio (JBR = JAVA_HOME), Android SDK in C:\dev\android-sdk, Docker Desktop, WSL, Node 26, Firebase CLI 16.
- Name check (search, not legal advice): no app or trademark "Loud Lines" found. loudlines.com is taken,
  loudlines.app looks free. com.benshirom.loudlines is not on Google Play.
- Repo: https://github.com/benshirom/loud-lines (public, all rights reserved, no license).
- Secret scanning + push protection on; fake token rejected with GH013. Local pre-commit gitleaks hook blocks a fake key.
- main protected (decision 0002).
- CI run 50172376379: secret scan, format/analyze/test, build android, build windows all green.
  iOS cancelled by GitHub macOS capacity; re-run started.
- Windows debug app runs: docs/evidence/phase-0/windows-empty-app.png.
- Android debug APK builds locally and in CI. Not yet run on a device.
- Supabase project "loud-lines": ref lryqzlblhmaixhgjjmyd, eu-central-1, free. DB password in C:\dev\secrets.
- Firebase project "loud-lines-app" created (free). No apps registered yet (Phase 1).
- Agents: scout (haiku), runner (haiku), reviewer (opus), builder (sonnet, own worktree) confirmed.
  Builder worktree works after moving global git config to GIT_CONFIG_GLOBAL=C:\dev\gitconfig
  (the Hebrew user folder broke it). Expert not run (may bill credits, Gate B).
- iOS CI green on run 50175464024.
- After restart: WSL 2 default, Docker 29.10.2 runs hello-world.
- Android emulator (AVD ll_api36 in C:\dev\avd): app runs, docs/evidence/phase-0/android-empty-app.png.
- Exit gate and SEC-1: docs/EVAL_REPORT.md.

- Phase 0 reviewer: 0 Critical, 1 Major, 6 Minor. All fixed in PR #2:
  Supabase secret rules + SEC-1 eval (Major), stray apps/client/supabase removed, names, true comments,
  READMEs, CI hardening (SHA pinning enforced, GitHub-owned actions only, persist-credentials false,
  Flutter commit check), fresh Windows screenshot.

- PR #2 merged with all 5 CI checks green; SEC-1 eval passed in CI (7 of 7). Phase 0 closed.
- GitHub spending limit confirmed by Ben's screenshots (2026-12-18): all account budgets 0 USD with
  "stop usage when budget limit is reached", no payment method. December usage: gross 1.76 USD, billed 0.00 USD.

In progress:
- Nothing. Phase 1 (feasibility spike, ends at Gate A) is next.

Blocked, and by what:
- S1 and S3 need Ben's Galaxy S25 Ultra by USB with USB debugging on.

Next 3 steps:
1. Phase 1 start: S2 sync spike (Supabase realtime, Windows + emulator) and S4 Windows pane spike, no phone needed.
2. S1 drawing and S3 widget on Ben's phone.
3. S5 iOS widget extension in CI, S6 guest upgrade with email code.

How to run things on this machine:
- Gradle/Java fail inside the agent sandbox: run C:\dev\tools\build-android.ps1 and emulator-smoke.ps1 from the terminal panel.
- Emulator AVD: ll_api36 (C:\dev\avd). Supabase project ref: lryqzlblhmaixhgjjmyd. Firebase project: loud-lines-app.
- /usage could not be read by the agent in Phase 0.

Open Critical / Major / Minor: none open.

Notes:
- Java/Gradle tools fail inside the agent sandbox ("Unable to establish loopback connection").
  Gradle builds run through scripts in C:\dev\tools from the terminal panel.
