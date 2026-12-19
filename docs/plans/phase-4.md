# Phase 4 plan: the live board

Written 2026-12-18 at the start of Phase 4 (docs/PLAN.md section 11). Branch `phase-4/live-board`.
Exit: SYNC-1, SYNC-2, SYNC-3, UNDO-1, CLEAR-1, COST-1, COST-2, PERF-1, PERF-2, PERF-3, PLAN-2.
Design: decision 0011 (operations, undo, clear, snapshots, view-only, invites). Who does what: PLAN.md section 7A.
Phase 4 is several sessions; each session ends with STATE.md and this table updated.

| # | Step | Who | Check | Status |
|---|---|---|---|---|
| 1 | Plan and decision 0011 | Lead | - | done |
| 2 | Migration: invites and join limit, leave and remove, undo-author trigger, `clear_page`, `page_snapshots` and `save_snapshot`, view-only boards (PLAN-2, incl. boards from a GUEST-2 move), `profiles.line_style`; per-page `page_seq` | Lead | `supabase db reset` | done (migration 20261218110000) |
| 3 | pgTAP for step 2; evals UNDO-1 (server half), CLEAR-1 (server half), PLAN-2; mutation runs; ACCESS-1 also covers snapshots and invites | Lead | `supabase test db`, `node evals/*.mjs` | done: 64 new db tests (129 total), BOARD-1 (joins, clears, tries and inserts at once), mutation runs; ACCESS-1 for snapshots and invites is in pgTAP, not yet in access1.mjs |
| 4 | Board engine in Dart, no Flutter: operations, reducer (visible set), pending operations on top, undo of own actions only | Lead | unit tests; UNDO-1 (client half) | done: lib/sync (board_op, page_state, sync_engine), test/page_state_test.dart 12 tests |
| 5 | SYNC-2 simulation: 10 fake clients, random actions, drops, reconnects, a fake server with seq; 100 runs of 100 actions | Lead (writes), runner (runs) | `flutter test test/sync2_test.dart` | done: SYNC-2 100/100 runs identical, nothing lost or doubled; mutation runs fail it |
| 6 | Sync service: outbox files, insert with retry, catch-up after seq, realtime feed of new operations, clear and page switch | Lead | SYNC-3 against the local stack (kill and reopen) | done: SupabaseOpServer, FileOutbox, evals/sync3.mjs (real process kill); board screen on the engine (decision 0012), evals/board_screen.mjs on the local stack |
| 7 | Live transport on the private channel: presence, batches of 200 ms, one batch may carry the end of one line and the start of the next | Lead | COST-1, COST-2, SYNC-1 (two clients) | done on the local stack: lib/sync/live_points.dart, live_channel.dart, live_session.dart; evals/sync1.mjs: 2950/2950 points live, p95 190 ms, 273 batches/min, alone 0; hosted numbers not measured |
| 8 | Rendering: tiles of the baked layer, rebuild only touched tiles off the frame path; real pen pressure and thinner pen base width | Lead | PERF-1, PERF-3 on Ben's phone | done (decision 0014): tiles of 0.125 rebuilt 2 per frame with toImageSync; pen base 0.7; on Ben's phone PERF-1 100% within 16.7 ms, PERF-3 0 dropped refreshes for 10 undos and 10 erases, PERF-2 491 ms (demo build). Not checked by eye with a real pen |
| 9 | Snapshots: write after 500 operations, open from snapshot plus newer operations | Lead | test: open equals full replay; PERF-2 | done; PERF-2 491 ms on Ben's phone in step 8 (demo build, no server); earlier: test/snapshot_test.dart, SYNC-2 with snapshots 100/100, undo_too_old on the server |
| 10 | Screens: board list with plan limits and view-only state, invite (code, link, share), join, members (leave, remove), history pages, text and photo panels, line style saved | builder (packets), Lead reviews | widget tests, RTL-1, A11Y-1 | done on the local stack (decision 0013): 3 builder packets, Lead wiring; migration 20261218120000 (current_invite); app tests 523, pgTAP 159, BOARD-SCREEN 3/3 with invite/join/leave/remove/history/text/photo end to end; sixth reviewer 0 Critical, 6 Major fixed. Not run on a phone or in an app window |
| 11 | Remove the fake friend, demo menu items and line lab from the real app path (keep them for screenshots only) | Lead | widget tests | done (decision 0013 "Step 11"): real app has no line lab or demo friend items; tag and people dots use real names from the members list; app tests 526, BOARD-SCREEN pass. Demo path kept for screenshots and widget tests. Not run in an app window |
| 12 | Hosted project: migrations after merge; Realtime "allow public access" off; ACCESS-1 public-join check | Lead | `migration list`, probe | done early with Ben's OK (2026-12-19): migrations pushed, public access off (Ben), evals/access1_public_hosted.mjs passes |
| 13 | Close: reviewer, EVAL_REPORT, learning note, STATE.md, PR | reviewer, Lead | 0 Critical / 0 Major open | |

Needs Ben:
- Ben's phone by USB for PERF-1, PERF-2, PERF-3 and the S Pen check (step 8).
- A second person or device for a real two-person check of SYNC-1 (the emulator can stand in for the eval).

Phase 3 Minors carried here: public channels off (step 12), export as a file instead of the clipboard (step 10),
file clean-up job for deleted boards (step 2 or a later Edge Function), welcome and account screens in RTL-1/A11Y-1.
