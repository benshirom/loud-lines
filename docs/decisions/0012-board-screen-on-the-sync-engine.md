# 0012: The board screen on the sync engine and live channel

Date: 2026-12-18. Status: accepted. Phase 4, end of steps 6 and 7.

## Decision
- `BoardModel` keeps its demo mode (fake friend, used by screenshots and widget tests) and gains a synced mode:
  `attach(LiveSession)`. In synced mode the finished lines are the reducer's visible items (`engine.visible`),
  friends' unfinished lines come from `LiveSession.ink`, and presence from the live channel.
- My line: `down/move/up` go to both the model (for painting under the finger) and the live session (batches,
  then one stroke operation with the same id).
- An erase gesture is worked out on the painted lines while the finger moves, and sent as one erase operation
  on finger up: `removed` = the visible items it touched, `pieces` = what is left, each piece pointing at the
  visible item it came from (`of`). Changes from the server during the gesture wait until finger up.
- Undo is `engine.undo()` (this device, this page, my own actions). Clear is `engine.clear()` and needs a network.
- Which board: until the board list (step 10), the app opens the board I joined last, or makes "Our board"
  (kind couple) when I have none. The board is remembered per user, so the app opens it without a network.
- The outbox file lives in the app support folder, read with `path_provider` (new direct dependency, Flutter team
  package; it was not in the lock before). The temp folder would be cleaned by the system and lose unsent lines.
- Unsent work is retried every 15 s while something waits (unsent work or no live channel), and when the app comes
  back to the front.

## Not done here
Tiles and baked layer (step 8), snapshots (step 9), board list, invites and members screens (step 10), removing the
demo path (step 11).

## Review fixes (2026-12-18, fourth reviewer)
- One folder per user (`outbox/<user id>/`: outbox and remembered board). Before, a second person signing in on the
  same device loaded the first person's outbox; the server refused those lines (not the author) and they were deleted.
- No drawing until the synced board is open (`waitForBoard`, `canDraw`): before, lines drawn while it opened lived
  only in memory and `attach` wiped them. Offline start works from the remembered board.
- The eraser works on anyone's lines (PLAN.md section 1); the first version allowed only my own.
- `detach` empties the screen and title, so the next person never sees this board.
- A clear sends a hint in the next batch (`LiveSession.clear`), so friends move to the new page at once.
- Smaller: retry only while something waits; a pen line still down is finished when the eraser is picked; a refused
  clear says so; undo errors are caught; `_followSignIn` sets the user before any wait.
- Open (Minor): the undo button is not greyed out yet (`BoardModel.canUndo` exists; the tool button has no disabled
  look). `SupabaseOpServer` reads every server error on a read or rpc as offline, so a refused clear may still show
  "needs a connection".
