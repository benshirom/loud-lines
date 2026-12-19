# Phase 5 plan: widget and Windows pane

Written 2026-12-19 at the start of Phase 5 (docs/PLAN.md section 11). Branch `phase-5/widget-pane`, from main at 75c4633.
Exit: WIDGET-1, WIDGET-2, WIN-1, WIN-2, plus Ben's check on his own phone and computer.
Builds on: decision 0005 (Android widget by silent FCM push, spike S3), 0006 (Windows pane owned by Progman, spike S4),
0008 (iOS widget in CI), 0011 (operations and page_seq), 0014 (tiled board). Widget rules: PLAN.md section 5.
Who does what: PLAN.md section 7A. The update path and the native pane are core areas: the Lead writes them.
Phase 5 is several sessions; each session ends with STATE.md and this table updated.

## The update path (to be fixed in decision 0015, step 1)
1. The app sees a drawing pause of about 20 s on a board, or goes to the background.
2. It paints the visible page into a small PNG (from the page state, not a screenshot), tagged with the page and its
   `page_seq` (widget rule 2).
3. It uploads the PNG to the private `board-files` bucket under `<board id>/widget/<seq>.png`.
4. It calls one Edge Function, `board-image`. The function checks with the caller's own sign-in that the caller may
   write on the board, keeps the image only if it is newer than the stored one, throttles per board (at most one push
   per board every 15 s; the app retries after the time the function returns), and sends a data-only FCM push to the
   devices that have a widget for this board. The push carries a short-lived signed URL on the storage host only.
5. On each phone, the Kotlin service (no Flutter) checks the host, downloads, keeps the image only if it is complete
   and newer, and redraws only the widgets set to that board.
6. My own widget is updated at once by my app, with no push.

Tables (new migration): `devices` (my push tokens, only my rows), `widget_boards` (which device has a widget for which
board; only members), `board_images` (newest image per board: page, seq, path, time). RLS on all three; removed
members get no pushes (the function checks membership at send time).

## Steps

| # | Step | Who | Check | Status |
|---|---|---|---|---|
| 1 | Plan and decision 0015 (update path, tables, throttle, image size, widget per board, hide option) | Lead | - | done (decision 0015) |
| 2 | Migration: `devices`, `widget_boards`, `board_images`, RPC "set newer image only"; storage rule for `<board>/widget/` | Lead | `supabase db reset`, pgTAP (incl. older seq refused, non-member refused, view-only refused); ACCESS-1 covers board images | done: migration 20261219110000, pgTAP +34 (197 total), mutation runs (no throttle, no newer check, no member filter) each fail it. ACCESS-1 script not yet extended |
| 3 | Edge Function `board-image`: caller check, newer only, throttle, signed URL, FCM HTTP v1 send; FCM key as a Supabase secret | Lead | evals/widget_push.mjs (fake FCM, local stack); mutation runs | done: supabase/functions/board-image (index.ts, fcm.ts); WIDGET-PUSH 12/12 checks (docs/evidence/phase-5/widget-push-2026-12-19T12-12-43.json); mutations (no own-device skip, no gone delete) fail it; in CI. Hosted secret not set yet (step 12) |
| 4 | App: pause and background detection, page to PNG, upload, call the function, retry after throttle; register the FCM token; update my own widget directly | Lead | unit tests (pause timer, newer only, retry); end to end on the local stack | done in Dart: lib/widget (board_image, widget_publisher, widget_server, widget_host, device_registration), wired in app.dart; test/widget_publisher_test.dart 9 tests (mutation: no pending check fails one); app tests 551; app code end to end in WIDGET-PUSH (test_stack_widget). Native side of the loudlines/widget channel (token, own widget, widget boards) is step 5; until then the channel does nothing |
| 5 | Android widget for real: each widget picks its board (setup screen when added), small and wide sizes, last good image offline, tap opens that board, "hide on home screen" per board (shows the board name, no drawing), never empty after setup | Lead (Kotlin, path and setup screen) | widget tests; Kotlin build in CI; WIDGET-2 | built: WidgetStore (board per widget, image per board, hidden, gone), BoardWidget states, WidgetConfigActivity (native chooser, so it works with the app closed; the Lead wrote it instead of a builder Flutter screen), BoardMessagingService (host check, newer only, 3 MB cap), MainActivity channel; Dart: setBoards, setServer, clearAll on sign-out, open board from a widget tap, images refreshed on start and resume. Not run on a phone yet |
| 6 | Android checks on Ben's phone: WIDGET-1 for the full chain (draw, pause, export, upload, push, widget) 20 runs; WIDGET-2 (two widgets, two boards, never mixed); Samsung "sleeping apps"; phone asleep on battery | runner (20 runs), Ben (hand checks) | WIDGET-1 19 of 20 within 60 s; WIDGET-2 0 mixes | WIDGET-1 PASS 20/20 (push to shown, app closed each run, p50 543 ms, max 1123 ms) and WIDGET-2 PASS (no image on the other board's widget) on Ben's S25 Ultra, local stack + real FCM, awake on USB: evals/widget_phone.mjs, widget-phone-2026-12-19T13-09-43.json. Ben's first hand check found the background-painting bug (fixed, see ATTEMPTS). Hosted, Ben 2026-12-19: push with the app closed PASS (after the FCM secret fix), 10 min asleep on battery PASS, Samsung sleeping apps PASS |
| 7 | Windows pane in the real app: no title bar, own move and resize handles, remember place, size and mode, keep its own logical size after a scale change, single instance (a second start brings the first one forward and passes an invite link), test-only channel methods only in test builds | Lead | widget tests where possible; `evals/win2_s4.ps1` adapted | built: frameless pane with painted edge that resizes, Flutter pane bar (drag, keep on top, close), place/size/mode saved in %LOCALAPPDATA%\LoudLines\pane.txt, own logical size on WM_DPICHANGED, single instance (second start hands its command line over; an invite code opens Join), test hooks only with LL_TEST_HOOKS. evals/win_pane_check.ps1 PASS 9/9 (win-pane-20261219-144605.json); mutation "no save after a move" fails it. Not checked: a real scale change, a real drag by hand, win2_s4.ps1 not yet adapted |
| 8 | Tray icon and menu (show, pin, desktop or normal mode, start with Windows, quit); "start with Windows" opt-in, off by default | Lead (native tray and menu; no Flutter settings rows needed: the setting lives in the tray menu) | build; hand check | Built 2026-12-19: windows/runner/tray_icon (click shows, right click menu: show, desktop / always on top / normal window, start with Windows, quit; Hebrew menu right to left when Windows is Hebrew; icon added again after an Explorer restart) and start_with_windows (HKCU Run value, off by default). Closing (pane bar, Alt+F4) hides to the tray; only Quit ends the app. evals/win_tray_check.ps1 PASS 13/13 (win-tray-20261219-152355), mutation close-quits fails. WIN-PANE still PASS (now quits through the tray command). NOT verified: a real sign-in start, a hand right click on the menu, icon after a real Explorer restart |
| 9 | WIN-1 and WIN-2 on the real pane: PC restart (with autostart), sleep, scale change, display change, Explorer restart, Win+D | Lead, Ben | WIN-1, WIN-2 evals and Ben's hand check | WIN-2 PASS 2026-12-19 on the real pane code (evals/win2_pane.ps1, win2-20261219-153301): desktop and pinned 5/5 visible after Win+D and 5/5 real clicks; a plain control window was hidden 20 times, so the presses happened. Weakness: a frameless window is never hidden by Win+D on Windows 11, so a mutation without the Progman owner still passes. WIN-1 by hand, Ben 2026-12-19 on the installed setup: start with Windows, scale 125% and back, sleep and wake, PC restart all fine. Explorer restart not repeated on the frameless pane |
| 10 | Windows installer: per-user install, no admin; check which warning screens appear unsigned (SmartScreen) and what signing would cost [verify] | builder (script from a packet), Lead | install, start, uninstall on Ben's PC | Built 2026-12-19 with no downloads: installer/windows (install.ps1, uninstall.ps1, build_installer.ps1 -> out/LoudLinesSetup.exe, 12 MB, IExpress from Windows, asInvoker so no admin prompt; release build against the hosted project; refuses a build with test hooks). Per user: %LOCALAPPDATA%\Programs\Loud Lines, Start menu shortcut, Installed apps entry; update quits the running pane through its tray command. evals/win_installer_check.ps1 PASS 15/15 (win-setup-20261219-154037), mutation entry-kept fails. NOT verified: SmartScreen on a downloaded copy (unsigned, so a warning is expected; a certificate costs money: Gate B). Inno Setup or MSIX would need a download or a certificate |
| 11 | iOS: widget reads the last image from the App Group file; snapshot test of the widget view (design A from decision 0008) in CI. No push on iOS (needs the paid Apple account, Gate B) | Lead | `s5-ios-widget` workflow | Done 2026-12-19: widget reads the last image from the App Group folder; AppDelegate saves on the widget channel and clears on sign-out. CI s5-ios-widget run 50513415291 PASS, RunnerTests snapshot 4/4 (attempt 2; attempt 1 missed the shared file in the committed project, see ATTEMPTS). Real iPhone: Gate B |
| 12 | Hosted project: push the migration, deploy `board-image`, set the FCM secret | Lead, with Ben's OK | `migration list`, function test on hosted | Done 2026-12-19 with Ben's OK ("as long as it does not hurt the plans": the migration does not touch plans). Dry run listed only 20261219110000; pushed; `migration list` matches. Secret FCM_SERVICE_ACCOUNT set from C:\dev\secrets (temp file deleted, never printed). board-image deployed. Probe as a stranger: function 401 without a token, 400 for an empty report; devices, widget_boards, board_images 401; widget_push_targets not exposed (404). NOT verified: a real push on hosted to a phone (needs a hosted build installed by cable) |
| 13 | Close: reviewer, EVAL_REPORT, learning note, STATE.md, PR | reviewer, Lead | 0 Critical / 0 Major open | |

## Needs Ben
- His phone on USB for steps 6 and 9-type checks; two widgets on the home screen for WIDGET-2.
- Samsung battery check by hand: phone unplugged, screen off for about 30 minutes, then a drawing from Windows.
- A PC restart with "start with Windows" on (step 9). A second screen only if he has one (WIN-1 "display change").
- OK before anything changes on the hosted project (step 12). The Firebase key stays in `C:\dev\secrets` and goes
  straight into Supabase secrets; it is never printed.

## Gates in this phase
- Gate B: a code-signing certificate for the installer, if Ben wants one (not needed while only Ben installs).
  The Apple account is not part of Phase 5.
- Gate C: the installer or the widget reaching anyone except Ben.

## Phase 1 Minors carried here
Remove the S4 test-only channel methods from release builds (step 7); limit the push URL to the storage host
(steps 3 and 5); the Firebase service account key is needed now for the function (step 3), so it stays.

## Not in this phase
A live widget on iOS (never promised; PLAN.md section 4), widget push on iOS (Gate B), Windows on ARM, a store listing.
