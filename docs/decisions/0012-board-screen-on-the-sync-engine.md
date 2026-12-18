# 0012: The board screen on the sync engine and live channel

Date: 2026-12-18. Status: accepted. Phase 4, end of steps 6 and 7.

## Decision
- `BoardModel` keeps its demo mode (fake friend, used by screenshots and widget tests) and gains a synced mode:
  `attach(LiveSession)`. In synced mode the finished lines are the reducer's visible items (`engine.visible`),
  friends' unfinished lines come from `LiveSession.ink`, and presence from the live channel.
- My line: `down/move/up` go to both the model (for painting under the finger) and the live session (batches,
  then one stroke operation with the same id).
- An erase gesture is worked out on a copy of the lines while the finger moves, and sent as one erase operation
  on finger up: `removed` = the visible items it touched, `pieces` = what is left, each piece pointing at the
  visible item it came from (`of`). Changes from the server during the gesture wait until finger up.
- Undo is `engine.undo()` (this device, this page, my own actions). Clear is `engine.clear()` and needs a network.
- Which board: until the board list (step 10), the app opens the board I joined last, or makes "Our board"
  (kind couple) when I have none.
- The outbox file lives in the app support folder, read with `path_provider` (new direct dependency, Flutter team
  package; it was not in the lock before). The temp folder would be cleaned by the system and lose unsent lines.
- Unsent work is retried every 15 s while something waits, and when the app comes back to the front.

## Not done here
Tiles and baked layer (step 8), snapshots (step 9), board list, invites and members screens (step 10), removing the
demo path (step 11).
