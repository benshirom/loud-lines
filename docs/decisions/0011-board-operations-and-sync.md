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
- Coordinates are board space (x 0..1, y 0..1.6), as in Phase 2.

## Undo
- `undo` targets one operation. It counts only when the target exists on the same page **and has the same
  author**; anything else is ignored by every device (UNDO-1), and the server refuses it (trigger on insert), so
  a modified app cannot undo someone else's line either.
- There is no redo and no undo of an undo. Undo depth: a device keeps its own last 50 actions on the live page.

## Clear: a new page, the old one stays in history
- `clear_page(board_id, page_id)` closes the given live page and opens the next one, in one transaction. If the
  given page is no longer live (someone cleared at the same moment), it does nothing and returns the live page,
  so two clears at once make one new page, not two.
- Operations for a closed page are refused (the Phase 3 insert policy). A device that drew offline on a page that
  was cleared meanwhile keeps those lines: their strokes are sent again as new operations on the new live page
  (new ids, same points), and its erases and undos of that old page are dropped, because they refer to a page that
  is now history. Nothing drawn is silently lost (SYNC-3), and history is never changed after the fact (CLEAR-1).
- Every closed page can be opened read-only from history (CLEAR-1).

## Snapshots (sync rule 10)
- Table `page_snapshots (page_id, upto_seq, items jsonb, made_by, created_at)`; `items` is the visible state at
  `upto_seq`: visible items with their drawing order, without the operations behind them.
- A device writes one with `save_snapshot()` when it has more than 500 operations after the last one. The server
  keeps a snapshot only if `upto_seq` is newer than the newest one and not above the page's newest `seq`.
- Opening a page: newest snapshot plus operations after `upto_seq`. Undo of an operation older than the snapshot is
  not possible (the device's own undo list is cleared when it loads from a snapshot); with snapshots every 500
  operations and 50 undo steps, this is rare.
- Trust: a member could write a wrong snapshot. A member can already erase everything, so this gives no new power
  to members, and non-members cannot write one (RLS). The operations stay, so a snapshot can be rebuilt.

## View-only boards (PLAN-2)
- A board can be written when its owner's plan covers it: per kind, the owner's oldest boards up to that kind's
  limit, and overall up to the plan's total cap. Others (after a downgrade or a GUEST-2 move) are view-only:
  members still read everything; new operations, snapshots, clears, invites and files are refused by the server.
  Nothing is deleted. Moving back up makes them writable again.

## Invites
- `invites (code, board_id, made_by, expires_at, revoked_at, uses)`: code of 8 characters from a 31-letter
  alphabet without look-alikes (about 40 bits), 7 days, revocable by the owner. Only server functions touch the
  table. `join_board(code)` is limited to 10 tries per user per 10 minutes (counted in a table, wrong tries too).
- Link form: `https://loudlines.app/j/<code>` later (domain not bought: Gate B); until then the app shows the code
  and a `loudlines://join/<code>` link.
- `leave_board(board)`; `remove_member(board, user)` by the owner. An owner who leaves hands the board to the
  longest-standing member, as `delete_my_account` does; the last member leaving deletes the board.

## Line style
`profiles.line_style` (`brush`, `fineLiner`, `marker`; default `brush`), set by the person (decision 0009).

## Local storage on the device
One folder per board under the app's support folder: the outbox (operations not yet confirmed, written before they
are shown as sent) and the last known page (snapshot plus operations). Plain JSON files: small, readable, no
database package. The outbox is written before the network call, so a killed app sends it on the next start
(SYNC-3); the device-made id makes a resend harmless.

## Rejected
- Order-dependent replay (undo of undo, redo): makes two devices disagree when operations cross on the network.
- Server-made snapshots in SQL: compacting jsonb strokes in plpgsql is slow and hard to read; an Edge Function
  could do it later if member-written snapshots cause trouble.
- A local SQL database (drift/sqlite): more moving parts than a per-board outbox needs today.
