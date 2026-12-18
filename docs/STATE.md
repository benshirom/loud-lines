Phase: 1 (feasibility spike). This branch (phase-1/s6-guest, from main) holds S6 only.
S1-S5 results are on their branches (PRs #5-#9).

S6 guest upgrade (2026-12-18), decision 0007:
- Separate local Supabase stack in spikes/s6 (supabase start --workdir spikes/s6), spike table with RLS,
  code-only email templates, Mailpit reads the codes. Hosted project NOT changed.
- GUEST-1 PASSES with the email code: 5 of 5 (same id, board kept, new sign-in works, wrong code refused,
  stranger sees nothing). evals/guest1_s6.mjs.
- Found: with "Confirm email" off, Supabase links an email with no code at all. Must stay on everywhere.
- GUEST-2 safe but not solved: same email on a second guest -> email_exists, nothing lost; merge path is Phase 3.
- Google/Apple linking not tested.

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
