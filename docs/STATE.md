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

In progress:
- PR #2 CI, then merge.

Blocked, and by what:
- GitHub spending limit 0: needs Ben in GitHub billing settings (Chrome blocks github.com for the agent).

Next 3 steps:
1. Reviewer closes Phase 0; fix findings.
2. Phase 1: S1 drawing spike, S2 sync spike (Supabase), S4 Windows pane.
3. Ben's phone by USB for S1/S3.

Open Critical / Major / Minor: none open.

Notes:
- Java/Gradle tools fail inside the agent sandbox ("Unable to establish loopback connection").
  Gradle builds run through scripts in C:\dev\tools from the terminal panel.
