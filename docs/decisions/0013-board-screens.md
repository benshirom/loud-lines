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
- **Invites.** A real 8-letter code from `create_invite`, the link `loudlines://join/<code>`, and the system share sheet
  (share_plus) on Android and iOS; on Windows the text goes to the clipboard. The join screen takes a code or a whole
  link (`parseInviteCode`). Opening the link from another app is not built: it needs URL handlers on each platform and
  the web domain (Gate B).
- **Members.** Owner first, then by joined time (no sort: Dart's sort is not stable and the next one is the heir).
  The owner removes people; everyone can leave, with a confirm step that says what happens (heir, deletion, new invite).
- **History.** Cleared pages, newest first; one opens read-only (`BoardModel.page`: same reducer as the engine,
  newest snapshot plus later operations).
- **Text and photo.** Operations of kind text (`{text, x, y, size, color}`) and photo (`{path, x, y, w, h}`). Both are
  placed across the middle of the board, a little lower each time (no moving: operations never change; erase and add
  again). Both erasers take a text or photo away whole. Photos are painted under the lines and texts over them, so a
  photo never hides a line and a text stays readable. Photos are uploaded to `board-files/<board id>/<id>.<ext>`
  before the operation is added, so adding a photo needs a network; the file type is read from the first bytes
  (JPEG, PNG or WebP, the bucket's list); image_picker shrinks photos to 1600 px.
- **Line style.** Saved on `profiles.line_style` when picked, loaded at sign-in (offline keeps this device's pick).
- **View-only boards.** The board shows a note; drawing, text, photo, clear, undo and invites are off. The owner keeps
  a board editable from the list (`pick_editable_board`).
- **Undo** is greyed out when there is nothing to take back (`BoardModel.canUndo`; closes the Minor in 0012).
- **Export** of account data goes to a file (Downloads on Windows, share sheet on phones) instead of the clipboard.

## New dependencies
- `share_plus` (Flutter Community, BSD-3): the system share sheet for invite links and the export file.
- `image_picker` (Flutter team, Apache-2.0): camera and photo library on phones, file picker on Windows.

## Not done here
Removing the demo path from the real app (step 11). Opening invite links from other apps (Gate B domain). Moving a
text or photo. A photo added offline (needs a queue of files; later).
