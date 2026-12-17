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
- Agents: scout (haiku), runner (haiku), reviewer (opus) confirmed on their models. Builder blocked, see below.

In progress:
- iOS CI re-run.

Blocked, and by what:
- Builder worktree isolation: "could not read the repository git config". Suspect: global git config
  under the Hebrew user folder. Moved to GIT_CONFIG_GLOBAL=C:\dev\gitconfig; retry after restart.
- Emulator, WSL, Docker, agent PATH: need a restart of the computer.
- Running on Android: emulator after restart, or Ben's phone by USB.

Next 3 steps:
1. After restart: builder smoke test, run app on emulator (or phone), confirm iOS CI green.
2. Close Phase 0: reviewer pass, EVAL_REPORT, Hebrew report.
3. Start Phase 1 spikes.

Open Critical / Major / Minor: none open.

Notes:
- Java/Gradle tools fail inside the agent sandbox ("Unable to establish loopback connection").
  Gradle builds run through scripts in C:\dev\tools from the terminal panel.
