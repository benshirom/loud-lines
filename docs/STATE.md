Phase: 0 (preparation)

Done, with evidence links:
- Plan copied to docs/PLAN.md. Project moved to C:\dev\loud-lines (decision 0001).
- Installed: Git 2.56.1, GitHub CLI 2.108.0, Flutter 3.50.3 (C:\dev\flutter), Supabase CLI 3.7.0 (checksum verified), gitleaks.
- Name check (search, not legal advice): no app named "Loud Lines" found on Google Play or the App Store,
  no "Loud Lines" trademark found in web results. loudlines.com is registered by someone else;
  loudlines.app and getloudlines.com look free (RDAP 404). com.benshirom.loudlines is not on Google Play.
- apps/client created (android, ios, windows). format, analyze, test pass locally.
- Windows debug build runs: docs/evidence/phase-0/windows-empty-app.png.
- Android debug APK builds (app-debug.apk). Not yet run on a device or emulator.
- Android SDK at C:\dev\android-sdk (platform-tools, emulator, platform 36, build-tools 36.1, NDK 28.2, system image 36).
  Java/Gradle tools fail inside the agent sandbox ("Unable to establish loopback connection"),
  so Gradle builds run through scripts in C:\dev\tools from the terminal panel.
- Supabase project "loud-lines" created: ref lryqzlblhmaixhgjjmyd, eu-central-1, free.
  DB password generated locally, stored in C:\dev\secrets (outside the repo). supabase/ initialized.
- Installed also: VS Build Tools 2026, Android Studio (JBR used as JAVA_HOME), Docker Desktop, WSL,
  Node 26 LTS, Firebase CLI 16. Hypervisor Platform enabled. A restart is needed.
- Agent files in .claude/agents (fields checked against docs).
- CI workflow written: .github/workflows/ci.yml. Not run yet.

In progress:
- GitHub CLI login and Firebase CLI login (Ben, in the terminal panel).

Blocked, and by what:
- Repo creation and CI runs: waiting for GitHub CLI login.
- Firebase project: waiting for Firebase CLI login.
- Emulator, WSL, Docker: waiting for a restart of the computer.

Next 3 steps:
1. Create repo, push, enable secret scanning and push protection, protect main.
2. Create Supabase project and Firebase project.
3. Run empty app on Windows and on the Android emulator; test each agent on its model.

Open Critical / Major / Minor: none.
