# 0013: The board screens (Phase 4 step 10)

Date: 2026-12-18. Status: accepted. Builds on 0011 (server rules) and 0012 (board screen on the engine).

## Decision
- **Which board opens.** At sign-in the app opens the board remembered for this user on this device (no network
  needed, as before). With none remembered, the board list is the home page; it has "new board" and "I have a code".
  The old automatic "board I joined last, or a new one" (`openMyBoard`) is gone: a guest who came to join a friend's
  board no longer gets an unwanted board of their own. After opening, the app checks the board on the server: gone
  from my list (left, removed or deleted) -> forget it and show the list; else its name and view-only state.
- **One service for the screens.** `lib/sync/board_directory.dart`: `BoardDirectory` (board list with member counts and
  `can_write_board`, plan and usage, create, pick editable, invite, join, members, leave, remove, history pages, page
  items, line style). `SupabaseBoardDirectory` is the real one; `DemoBoardDirectory` holds pretend data for the demo
  path and widget tests. Refusals come back as `BoardRefused(code)` with the server's reason word; network trouble as
  `OfflineException`. The screens never see raw errors.
- **Invites.** A real 8-letter code: the invite page asks `current_invite` (migration 20261218120000), which gives
  my newest open code that works for more than a day, else a new one, so opening the page never uses up the 20 open
  invites; "New code" revokes the shown code and calls `create_invite`. With the code: the link
  `loudlines://join/<code>` and the system share sheet
  (share_plus) on Android and iOS; on Windows the text goes to the clipboard. The join screen takes a code or a whole
  link (`parseInviteCode`). Opening the link from another app is not built: it needs URL handlers on each platform and
  the web domain (Gate B).
- **Members.** Owner first, then by joined time (no sort: Dart's sort is not stable and the next one is the heir).
  The owner removes people; everyone can leave, with a confirm step that says what happens (heir, deletion, a code that still works).
- **History.** Cleared pages, newest first; one opens read-only (`BoardModel.page`: same reducer as the engine,
  newest snapshot plus later operations).
- **Text and photo.** Operations of kind text (`{text, x, y, size, color}`) and photo (`{path, x, y, w, h}`). Both are
  placed across the middle of the board, a little lower each time (no moving: operations never change; erase and add
  again). Both erasers take a text or photo away whole. Photos are painted under the lines and texts over them, so a
  photo never hides a line and a text stays readable. Photos are uploaded to `board-files/<board id>/<id>.<ext>`
  before the operation is added, so adding a photo needs a network. Every picked photo is decoded at most 1600 px
  on its long side and saved again as PNG from its pixels (`cleanPhoto`), so no location or other metadata leaves
  the device (the picker keeps EXIF on Android and ignores sizes on Windows); the upload type is read from the first
  bytes. Photos are shown decoded at most 1600 px, and a file claiming more than 40 million pixels is not shown.
- **Line style.** Saved on `profiles.line_style` when picked, loaded at sign-in (offline keeps this device's pick).
- **View-only boards.** The board shows a note; drawing, text, photo, clear, undo and invites are off. The owner keeps
  a board editable from the list (`pick_editable_board`).
- **Undo** is greyed out when there is nothing to take back (`BoardModel.canUndo`; closes the Minor in 0012).
- **Export** of account data goes to a file (Downloads on Windows, share sheet on phones) instead of the clipboard.

## Keeping the open board right (review fixes)
- The app checks the open board on the server (still mine, name, view-only) after opening, after a failed open,
  when an operation is refused, back from the board list, when the app comes to the front, and every minute.
  A board I was removed from, or one that was deleted, is closed and forgotten, and the list becomes the home page.
- A refused operation (view-only board, or not a member any more) leaves the outbox as before (decision 0011); the
  board page now says so ("the last change was not saved").
- The live session catches up once more right after joining the channel, so an operation stored between the first
  catch-up and the join is not missed (it made the end-to-end test flaky).

## Step 11: no demo parts in the real app (2026-12-18)
- Signed in to a server, the board menu has no line lab and no demo friend items ("Omer draws again", "Empty board");
  they stay in the demo (no server) for screenshots and widget tests (`BoardScreen.onLineLab` null hides them).
- The "is drawing" tag and the people dots use real names from the members list (`BoardModel.setNames`, read in
  the board check). A person here whose name is not known yet shows as "someone" and makes the app check once.
- The demo friend never plays on a synced board (it already did not; the model starts without it).

## New dependencies
- `share_plus` (Flutter Community, BSD-3): the system share sheet for invite links and the export file.
- `image_picker` (Flutter team, Apache-2.0): camera and photo library on phones, file picker on Windows.

## Not done here
Opening invite links from other apps (Gate B domain). Moving a
text or photo. A photo added offline (needs a queue of files; later).
