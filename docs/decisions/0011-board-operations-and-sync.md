# 0011: Board operations, undo, clear, snapshots and view-only boards

Date: 2026-12-18. Status: accepted for Phase 4. Builds on 0003 (drawing), 0004 (live transport), 0010 (schema).

## The board is a set of operations, and what is visible does not depend on their order
Each operation has a device-made `id`, a global `seq`, and a `page_seq` (1, 2, 3 ... per page). What is on the
page is a pure function of the set of operations, so two devices that hold the same operations show the same
page, whatever order they arrived in (SYNC-2). `page_seq` is used only for drawing order (which line lies on top)
and for catch-up ("give me everything on this page after page_seq N", sync rule 7).

Why `page_seq` and not `seq`: `seq` is an identity value taken before the insert commits, so two inserts can
commit out of `seq` order, and "everything after seq N" can skip one forever. `page_seq` is given out by a trigger
while it holds the page row until commit, so on one page the numbers commit in order with no gaps; a device that
sees a gap knows it missed something. The same row lock orders inserts against `clear_page` (BOARD-1: 30 inserts
at once numbered 1..31; inserts racing a clear are stored before it or refused with `page_closed`).

How others learn of a new operation: after a successful insert, the author's device sends one small broadcast
(`{op: id, page_seq}`) on the board channel, only when someone else is there (as for live points); receivers fetch
everything after their last `page_seq`. Nobody there: nothing is sent; the next open catches up. No Postgres
change feed (it costs a message per receiver and adds an RLS check per change).

Operation kinds and payloads (`operations.payload`, at most 64 KB):

| kind | payload | Adds | Removes |
|---|---|---|---|
| `stroke` | `{style, color, points: [[x, y, ms, pressure?], ...]}` | one line, id = operation id | - |
| `erase` | `{removed: [item id, ...], pieces: [{id, of, points}]}` | the pieces left of partly erased lines | the listed items |
| `text` | `{text, x, y, size, color}` | one text item | - |
| `photo` | `{path, x, y, w, h}` (file in `board-files/<board id>/`) | one photo item | - |
| `undo` | `{target: operation id}` | - | takes back the target |

- An item is visible when the operation that added it is not undone, and no erase that is not undone lists it.
- A piece keeps the style, color, author and drawing order of the line it came from (`of`), so erasing part of a
  friend's line never lifts it above newer lines.
- Two people erasing parts of the same line at once: only the later erase's pieces count (highest page_seq, then id),
  so the line does not come back whole. Undo of the later erase lets the earlier one decide again.
- Coordinates are board space (x 0..1, y 0..1.6), as in Phase 2.

## Undo
- `undo` targets one operation. It counts only when the target exists on the same page **and has the same
  author**; anything else is ignored by every device (UNDO-1), and the server refuses it (trigger on insert), so
  a modified app cannot undo someone else's line either.
- There is no redo and no undo of an undo. Undo depth: a device keeps its own last 50 actions on the live page,
  made since the app started (not actions from another device or from before a restart).

## Clear: a new page, the old one stays in history
- `clear_page(board_id, page_id)` closes the given live page and opens the next one, in one transaction. If the
  given page is no longer live (someone cleared at the same moment), it does nothing and returns the live page,
  so two clears at once make one new page, not two.
- Operations for a closed page are refused (the Phase 3 insert policy). A device that drew offline on a page that
  was cleared meanwhile keeps those lines: what its unsent work shows (its own lines, texts and photos as its own
  unsent erases and undos left them) is sent again as new operations on the new live page (new ids); the erases and
  undos themselves are dropped, because they refer to a page that is now history. So a line it undid offline does
  not come back, and of a line it partly erased only the piece moves. Nothing drawn is silently lost (SYNC-3), and history is never changed after the fact (CLEAR-1).
- Every closed page can be opened read-only from history (CLEAR-1).

## Snapshots (sync rule 10)
- Table `page_snapshots (page_id, upto_seq, items jsonb, made_by, created_at)`; `upto_seq` is a `page_seq`, and
  `items` is the visible state at that point: visible items with their drawing order, without the operations behind them.
- A device writes one with `save_snapshot()` when it has more than 500 operations after the last one. The server
  keeps a snapshot only if the page is still live, `upto_seq` is newer than the newest snapshot and not above the
  page's last `page_seq`. The two newest are kept.
- Opening a page: newest snapshot plus operations after `upto_seq`. Undo of an operation older than the snapshot is
  not possible (the device's own undo list is cleared when it loads from a snapshot); with snapshots every 500
  operations and 50 undo steps, this is rare.
- Trust: a member could write a wrong snapshot of the **live** page. A member can already erase everything there,
  so this gives no new power, and non-members cannot write one (RLS). A cleared page takes no new snapshot, so
  history never changes (reviewer, Phase 4). The operations stay, so a snapshot can be rebuilt.
- Known gap (Minor): a member could clear, add one operation, and write an 8 MB snapshot, again and again. A limit
  on clears or snapshot size per day is needed before Gate C.

## View-only boards (PLAN-2)
- The owner's plan has slots: per kind a number of boards, plus a total cap. The owner's boards take slots in this
  order: boards the owner picked with `pick_editable_board()` (newest pick first), then the most recently used
  (the live page's last operation, else the board's creation time), then the newest. This is PLAN.md section 2:
  "the user chooses which board stays editable; the default is the most recently used one".
- A board takes the smallest kind slot that has room and holds its member limit. So a couple board (2) fits an open
  slot (10) after an upgrade to plan 3, and an open board (10) has no slot on plan 2 (max 5).
- Boards without a slot (after a downgrade or a GUEST-2 move) are view-only: members still read everything; new
  operations, snapshots, clears, invites and files are refused by the server. Nothing is deleted. Moving back up
  makes them writable again. Since a view-only board gets no new operations, its place in the order does not change.

## Invites
- `invites (code, board_id, made_by, created_at, expires_at, revoked_at)`: code of 8 characters from a 31-letter
  alphabet without look-alikes (about 40 bits), 7 days. The person who made it and the board owner can revoke it.
  Only server functions touch the table. `join_board(code)` allows 10 tries per user per 10 minutes (counted in a
  table, wrong tries too). The lock that makes tries at once count one by one was not proven by a mutation run
  (15 tries at once did not overlap on the local stack); it stays as a defense.
- Link form: `https://loudlines.app/j/<code>` later (domain not bought: Gate B); until then the app shows the code
  and a `loudlines://join/<code>` link.
- `leave_board(board)`: an owner who leaves hands the board to the longest-standing member, as `delete_my_account`
  does; the last member leaving deletes the board. Invites made by the person who leaves are revoked.
- `remove_member(board, user)` by the owner revokes **every** open invite of the board, so the removed person
  cannot come back with a code they made or saw (reviewer Critical, Phase 4). The owner makes a new invite.
- A removed member may still receive live broadcasts until the channel checks again; handle in the live channel step.

## Errors a stranger sees
Triggers run before the insert policy. The operation trigger refuses a non-member first with `not_member`, so a
stranger never learns whether a page is closed or who wrote an operation.

## Line style
`profiles.line_style` (`brush`, `fineLiner`, `marker`; default `brush`), set by the person (decision 0009).

## Local storage on the device
One folder per board under the app's support folder: the outbox (operations not yet confirmed, written before they
are shown as sent) and the last known page (snapshot plus operations). Plain JSON files: small, readable, no
database package. The outbox is written before the network call, so a killed app sends it on the next start
(SYNC-3); the device-made id makes a resend harmless.

## Server adapter and outbox (Phase 4 step 6)
- `SupabaseOpServer` maps answers: 23505 -> duplicate, `page_closed` -> page closed; only known permanent refusals
  -> refused (dropped from the outbox and reported): 42501, 23514, 23502, 23503, 22P02, 22023, and P0001 with
  `undo_not_own`, `photo_outside_board` or `clear_through_function`. Everything else (gateway 502, 503, statement
  time-out, network errors, expired sign-in) -> offline (kept). Signed out, nothing is sent (anon would be refused and
  that must never empty the outbox). Reviewer Critical, Phase 4: unknown errors used to delete queued lines.
- Known gap (Minor): a permanent error not on the list keeps the line at the head of the outbox forever and blocks the
  lines after it. Needs an attempt count and a message to the person before Gate C.
- The outbox file also keeps the last known live page, so drawing works when the app starts offline (sync rule 3).
  A line is saved the moment it is drawn, not after earlier sends finish.
  Catch-up must ask `order(page_seq, ascending: true)`: the Dart client sorts descending by default (SYNC-3 caught it).
- `http` became a direct dependency (it already came with supabase, same version 1.7.0) only to catch its
  `ClientException`, the network error the Data API client throws on Windows.
- `FileOutbox` writes a temporary file and renames it, so a kill in the middle leaves the old outbox, never half a file.
- SYNC-3 is proven with the engine in a separate process that is killed hard (`evals/sync3.mjs`, 4 cases); the app
  screen still has to use the engine (step 6 is done when the board screen does). Not tested: a kill in the middle of
  writing the outbox file (the temp-file-and-rename design is argued, not measured).

## Rejected
- Order-dependent replay (undo of undo, redo): makes two devices disagree when operations cross on the network.
- Server-made snapshots in SQL: compacting jsonb strokes in plpgsql is slow and hard to read; an Edge Function
  could do it later if member-written snapshots cause trouble.
- A local SQL database (drift/sqlite): more moving parts than a per-board outbox needs today.

## Snapshots in the app (Phase 4 step 9, 2026-12-18)
- The engine opens a page from its newest snapshot (`latestSnapshot`) and fetches only later operations; after
  `snapshotEvery` (500) numbered operations past its base it writes one (`save_snapshot`, at most one try a minute)
  and, when kept, folds those operations into its base.
- A snapshot holds the visible items **and markers for erased items** (no points; `gone`), each marked `pieced`
  when an erase already cut pieces from it. Without them a device opened from a snapshot differed from a full replay
  when two people erased the same line at the same time (SYNC-2 with snapshots: 18 of 100 runs differed).
- Concurrent partial erases: the **first** erase decides now (it was the last). A snapshot holds the first erase's
  pieces and no longer the line, so a later erase could not replace them there.
- Server (migration 20261218110000, not yet on the hosted project): `number_operation` refuses an undo of an
  operation that a snapshot holds (`undo_too_old`, P0001, a permanent refusal in the app); `save_snapshot` takes the
  page row lock and does not keep a snapshot when a later undo takes back an operation it would hold. Both under the
  same lock, so they never cross.
- Checks: test/snapshot_test.dart (50 random boards: snapshot open equals full replay; undo stops at the snapshot;
  a landed-but-unconfirmed line is not resent forever); SYNC-2 with a snapshot every 12 operations, 100/100;
  pgTAP 147; a local-stack test (test_stack). Mutations (last erase decides, no `pieced`, no `gone` markers,
  either server check removed) all fail. PERF-2 (open time on Ben's phone) not measured.

### Review fixes (fifth reviewer, 2026-12-18)
- Snapshot items had a stroke's points twice (in `payload` and `points`), and markers kept the whole line in
  `payload`. Now the payload in a snapshot has no `points`; a marker is only id, source, rank and style. A device
  does not send a snapshot over 8 MB (it would only be refused every minute). Markers are never pruned: a page with
  tens of thousands of erased lines may stop getting new snapshots until it is cleared (Minor, measured nowhere yet).
- A snapshot ends `snapshotLag` (200) operations behind the newest one, so a fold no longer wipes everyone's
  recent undo. The text above ("undo older than the snapshot is rare") was false before this.
- A snapshot that does not read (written wrong by a member, or with a kind this app does not know) is ignored and
  the page opens from all its operations. Before, it broke every device on that page until a clear.
- Opening with an outbox asks the server about the waiting ids only (`knownIds`), not the whole page.
- snapshot_test now erases the same line on two devices at once; each part of the snapshot rule fails it on its own.
