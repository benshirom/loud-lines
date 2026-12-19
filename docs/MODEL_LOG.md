# Model log

Delegated work. See `docs/PLAN.md` section 7A, quality guard 6 and 7.

| Date | Task type | Agent / model | Passed first time | Rework needed |
|---|---|---|---|---|
| 2026-12-18 | smoke test: find a class | scout / claude-haiku-5-5 | yes | no |
| 2026-12-18 | smoke test: run flutter --version | runner / claude-haiku-5-5 | yes (correctly reported failure: stale PATH in agent env) | no |
| 2026-12-18 | smoke test: comment check | reviewer / claude-opus-5-5 | yes (found 3 Minor, fixed) | no |
| 2026-12-18 | smoke test: worktree | builder / not started | no: worktree isolation could not read git config (Hebrew user path suspected). Retry after restart with GIT_CONFIG_GLOBAL=C:\dev\gitconfig | no rework: environment fix, retry passed (next row) |
| 2026-12-18 | smoke test: worktree (retry after restart) | builder / claude-sonnet-5-5 | yes: ran in .claude/worktrees/agent-*, git status clean | no |
| 2026-12-18 | expert | expert / fable | not run: may bill usage credits (Gate B). File fields verified only | - |
| 2026-12-18 | Phase 1 close | reviewer / (agent default) | yes: 0 Critical, 3 Major, 10 Minor; all fixed or written down (STATE.md) | no rework of agent output |
| 2026-12-18 | Phase 2 review (direction A) | reviewer / (agent default) | yes: 0 Critical, 2 Major (board bounds; generic tool bar and menu), 12 Minor; all fixed except: Ben's real phone run, slogan wording (Ben) | no rework of agent output |
| 2026-12-18 | Phase 3 screens: welcome and account (from a full packet) | builder / (agent default) | yes: 30 new tests, analyze clean; error codes checked by the Lead against the local stack | small: Lead fixed 4 texts (a wrong claim that guest boards live on the device, gendered Hebrew, "1 boards") and wired the screens. Worktree started from an old commit; builder copied files to compile |
| 2026-12-18 | Phase 3 close review | reviewer / (agent default) | yes: 0 Critical, 2 Major (GUEST-2 stranding, weak clean-up test), 9 Minor, with probes; all Major fixed | no rework of agent output |
| 2026-12-18 | Phase 4 server rules review (migration 20261218110000) | reviewer / (agent default) | yes: 1 Critical (removed member rejoins), 4 Major (upgrade across kinds, snapshot of history, page_seq hole, spec: user picks editable board), 4 Minor, all with probes; all Critical/Major fixed same day | no rework of agent output |
| 2026-12-18 | Phase 4 sync engine and SYNC-3 review | reviewer / (agent default) | yes: 1 Critical (unknown errors deleted queued lines), 3 Major (save timing, undone line back after clear, no drawing when starting offline), 4 Minor, with probes; all fixed same day | no rework of agent output |
| 2026-12-18 | Phase 4 live channel and SYNC-1 review | reviewer / (agent default) | yes: 0 Critical, 5 Major (weak eval, ghost live lines, message budget with hints and presence, stop during start, unchecked batches), 6 Minor, with probes; all Major fixed same day | no rework of agent output |
| 2026-12-18 | Phase 4 board screen on the engine review | reviewer / (agent default) | yes: 2 Critical (outbox shared between users, lines lost while opening), 4 Major, 5 Minor, with probes on the local stack; all Critical and Major fixed same day | no rework of agent output |
| 2026-12-18 | Phase 4 snapshots review | reviewer / (agent default) | yes: 0 Critical, 4 Major, 5 Minor, with probes; all Major fixed same day | no rework of agent output |
| 2026-12-18 | Phase 4 step 10 packet A: board list and join screens | builder / (agent default) | no: first run blocked by its worktree (old commit); passed after it worked in the main checkout: 94 tests, analyze clean | none in its files; Lead fixed the app wiring around them |
| 2026-12-18 | Phase 4 step 10 packet B: invite, members, history screens, share helper | builder / (agent default) | no: same worktree block; then 102 tests, analyze clean | Lead fixed the member order in the directory (heir); rtl1 test updated by the Lead |
| 2026-12-18 | Phase 4 step 10 packet C: text and photo panels, ToolButton enabled, export as a file | builder / (agent default) | no: same worktree block; then 99 tests, analyze clean | Lead added photo type detection (PNG on Windows) |
| 2026-12-18 | Phase 4 step 10 review (screens) | reviewer / (agent default) | yes: 0 Critical, 6 Major (removed board never closed, view-only/removed learned once and refused lines silent, photo EXIF and no shrink on Windows, invites used up, iOS camera keys, huge photo), ~15 Minor, with stack probes and mutations; all Major fixed same day | no rework of agent output |
| 2026-12-19 | Phase 4 step 13 close review (steps 8, 11, PERF eval, Google flag, exit list) | reviewer / (agent default) | yes: first run lost when the session restarted; second run 1 Critical (tile image chain), 2 Major (texts not repainted, hosted public channels), 9 Minor, with probes | C1, M1 and 5 Minors fixed same day; M2 needs Ben (dashboard) |
| Phase 4 close re-check (fixes 10df8d8, 86a7ed7, 65d275a) | reviewer / (agent default) | yes (resumed after the usage limit): no Critical or Major, 5 Minors with probes, "Phase 4 can close" | Minors 1-5 fixed same day |
| 2026-12-19 | reviewer | Phase 5 close review (migration, board-image function, widget Dart/Android, Windows runner, installer, iOS) | report pending |
| 2026-12-19 | Phase 6 step 8 packet: admin site pages plans, reports, support, log | builder / (agent default) | no: blocked before any change (write tools locked to a worktree from an old commit without apps/admin) | Lead wrote the pages itself |
| 2026-12-19 | Phase 6 close review (migrations 20261220100000-140000, admin function, apps/admin, app screens) | reviewer / (agent default) | yes: 0 Critical, 3 Major (consent by any member and after leaving; renames not blocked; blocked person back through a guest transfer), 7 Minor, all with probes; reran pgTAP 436, ADMIN-1 115/115, ADMIN-FN 20/20 and a mutation | all Major and most Minors fixed same day (migration 20261220150000) |
