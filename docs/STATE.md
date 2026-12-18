Phase: 1 (feasibility spike). This branch (phase-1/s6-guest, from main) holds S6 only.
S1-S5 results are on their branches (PRs #5-#9).

S6 guest upgrade (2026-12-18), decision 0007:
- Separate local Supabase stack in spikes/s6 (supabase start --workdir spikes/s6), spike table with RLS,
  code-only email templates, Mailpit reads the codes. Hosted project NOT changed.
- GUEST-1 PASSES with the email code: 5 of 5 (same id, board kept, new sign-in works, wrong code refused,
  stranger sees nothing). evals/guest1_s6.mjs.
- Found: with "Confirm email" off, linking an email sent no code at all. Must stay on everywhere.
- GUEST-2 safe but not solved: same email on a second guest -> email_exists, nothing lost; merge path is Phase 3.
- Google/Apple linking not tested.
Phase: 1 (feasibility spike). This branch (phase-1/s4-pane, from main) holds S4 only.
S1, S2 and S3 results are on their branches (PRs #5, #6, #7).

S4 Windows pane (2026-12-18), decision 0006:
- Native DesktopPane in windows/runner (desktop mode = owned by Progman, at the bottom; pinned; normal),
  channel loudlines/pane. Spike screen lib/spikes/s4_pane/s4_main.dart.
- WIN-2 PASSES: after Win+D the desktop-mode pane stayed and took a click 5 of 5 (control: normal 0 of 5).
  evals/win2_s4.ps1.
- WIN-1 partly: Explorer restart PASSES (re-attached; evals/win1_s4_explorer.ps1, Ben's OK).
  Scale change 125%/150% PASSES (Ben + event log). Sleep NOT VERIFIED (not done yet; Ben will test later).
  Second monitor and PC restart NOT VERIFIED (one screen; autostart is Phase 5).
- Minor for Phase 5: pane not square after scale change; title bar; autostart and saved position.
- Note: Ben's display may still be at 150% scale after the test (last dpi seen: 144).

Next 3 steps:
1. S5 iOS app + widget extension in CI.
2. S6 guest upgrade with email code.
3. Gate A report to Ben (all six spikes, numbers, recommendation).
Phase: 1 (feasibility spike). This branch (phase-1/s3-widget, from main) holds S3 only.
S1 and S2 results are in docs/STATE.md on phase-1/s2-sync (PRs #5 and #6); merge those first.

S3 widget so far (2026-12-18):
- Firebase Android app registered with Ben's OK: project loud-lines-app,
  app id 1:944033704149:android:acb683d3273c84babf9a5c. Config in C:\dev\secrets\google-services.json,
  read by Gradle (no Google Services plugin). Without the file the app builds without push (CI).
- Kotlin widget + FCM data-message service written. Debug APK on the phone; push token received.
- Service account key created by Ben in the Firebase console: C:\dev\secrets\firebase-admin.json.
- Image sent inside the push (tiny PNG, data: URL), so no storage bucket was created.
- WIDGET-1 PASSES: 20 of 20 with the app closed, p50 430 ms, max 493 ms (screen on, USB, Wi-Fi).
  evals/widget1_s3.mjs. Limits (no download, no full chain, no Doze) in decision 0005.

Next 3 steps:
1. S4 Windows pane spike (no phone needed).
2. S5 iOS app + widget extension in CI.
3. S6 guest upgrade with email code. Then Gate A report.
Phase: 1 (feasibility spike), started 2026-12-18 on branch phase-1/s1-drawing.
Phase: 1 (feasibility spike), started 2026-12-18. S1 on branch phase-1/s1-drawing (PR #5), S2 on phase-1/s2-sync (built on S1).

Phase 1 so far:
- Ben's phone connected: SM-S938B (S25 Ultra), adb serial R5CY52PQS0A, 120 Hz, pixel ratio 3.0.
  The screen must stay on and unlocked during a run (Ben may turn on "Stay awake").
- S1 spike code: apps/client/lib/spikes/s1_drawing/. Decision 0003 (perfect_freehand + baked image).
  Fake finger draws 10 s per render mode on a 2,000-stroke page; prints S1RESULT JSON.
- Eval script: evals/perf1_s1_android.ps1 [-Runs N] (terminal panel; profile APK; saves docs/evidence/phase-1/).
- Windows eval: evals/perf1_s1_windows.ps1 [-Runs N] (writes the result through S1_OUT, app exits by itself).
- S1 Android result (4 valid runs): vectorPaths FAILS PERF-1 (44 fps, 0% within 16.7 ms);
  bakedImage PASSES PERF-1 (118.8 fps, 100% within 16.7 ms and 8.3 ms, 13-15 dropped refreshes per 10 s,
  max gap 16.65 ms, baking a finished line <= 0.68 ms).
- Harness problems found and fixed on the way: docs/ATTEMPTS.md (5 rows, 2026-12-18).
- S1 Windows result (3 valid runs, window 1264x605): vectorPaths FAILS (15 fps); bakedImage PASSES
  (53-61 fps, 100% within 16.7 ms, 0 dropped, p95 <= 4.4 ms).
- Ben drew with his finger on the phone: touch and look excellent. S Pen line too thick: width is simulated
  from speed, real pen pressure ignored. Requirement for Phase 4 (decision 0003).
- S1 rebuild cost (undo/erase redraws all ~2,030 strokes): phone gap 75-83 ms, Windows 104-120 ms.
  Design consequence in decision 0003 (tiles or a recent layer, rebuild off the frame path, PERF-3 proposed).
- S1 DONE: PERF-1 passes with the baked image on phone and Windows. Branch phase-1/s1-drawing, PR #5.
- S2 sync (decision 0004): Supabase Broadcast + Presence behind LiveTransport. eval evals/sync1_s2.ps1.
  SYNC-1 passes both ways (round trip p95 188 ms Windows->phone, 179 ms phone->Windows, 0 lost).
  COST-1 passes (0 sent alone). Cost: 360k-546k messages per pair per month; Free fits 3-5 pairs.
  Peak limit (100/s on Free): about 3 pairs drawing at the same second at the spike rate, about 5 at the
  COST-2 budget (if received messages count toward it, not checked). Public channel used (spike only).
  Client key: C:\dev\secrets\supabase-client.json (publishable key, outside the repo).

S1 still open:
- Nothing blocking. Windows full-screen and 4K not measured (check in S4).

Next 3 steps:
1. S4 Windows pane spike (no phone needed).
2. S3 widget on the phone (needs a Firebase app registration: ask Ben first).
3. S5 iOS widget extension in CI, S6 guest upgrade with email code.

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
