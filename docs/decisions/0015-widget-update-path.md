# 0015: Widget update path: board image, one Edge Function, push only to devices with that widget

Date: 2026-12-19. Status: accepted (Phase 5 step 1). Builds on 0005 (S3 push path) and 0011 (pages, page_seq).

## Decision

### Order of images
An image stands for one moment of a board: its live page **number** and that page's **page_seq**. Image A is newer
than image B when (number, page_seq) is larger. A clear opens the next page with page_seq 0, so the widget shows the
empty page after a clear (widget rule 2). A view-only board never changes, so it gets no new images.

### The path
1. The app sees a pause of 20 s after the last own operation on the open board, or the app goes to the background
   with unsent widget changes.
2. It paints the visible page from the page state into a PNG (the board's own shape, long side 800 px, paper
   background, no photos larger than the board). Not a screenshot: no menus, no friends' live ink.
3. It uploads to `board-files/<board id>/widget/<page number>-<page_seq>.png` (existing "members add to a writable
   board" storage rule).
4. It calls the Edge Function `board-image` with board, page, seq, path and its own device id.
5. The function calls `public.set_board_image(...)` **with the caller's own token** (so RLS and the writer check are
   the database's, not the function's). The RPC:
   - refuses non-members (`not_member`), view-only boards (`board_view_only`), a page that is not the board's live
     page (`page_closed`), a seq past the page's newest operation (`seq_ahead`), a path outside
     `<board>/widget/` or a file that does not exist (`bad_path`);
   - keeps the image only when it is newer than the stored one (`older` otherwise; never an error);
   - throttles: a push at most every 15 s per board. It answers `push: true` (and marks the image pushed) or
     `push: false, retry_after: <seconds>`, or `push: false` when this image was already pushed.
   The app calls again after `retry_after` with the same image, so the last image of a burst is always pushed.
6. With `push: true`, the function (service role) reads the push tokens of devices that have a widget for this board
   (`widget_boards`) and whose user is still a member, minus the caller's own device. It makes a signed URL for the
   image (6 hours) and sends a data-only, normal-priority FCM HTTP v1 message per token: board, page number, seq, url.
   Tokens that FCM calls unregistered are deleted. The replaced image file is removed from storage.
7. On the phone, the Kotlin service (no Flutter) checks that the URL is https on the project's storage host,
   downloads, keeps the image only if it decodes and is newer for that board, and redraws only the widgets set to
   that board. My own widgets are updated by my app directly from the PNG it made, with no push.

### Tables (migration 20261219110000)
- `devices`: id, user, push token (unique), platform (`android`, `ios`), updated. A user sees only their own rows.
  `register_device(token, platform)` makes or takes over the row for a token (a phone that changed account).
- `widget_boards`: (device, board). `set_widget_boards(device, boards[])` replaces the device's list; only own devices
  and boards the user is a member of are kept.
- `board_images`: one row per board: page, page number, page_seq, path, by, time, pushed key and time. Members read
  their boards' rows (a phone that was offline can ask for the newest image when the app opens).
- RLS on all three; writes only through the functions. The Edge Function reads tokens with the service role.

### Widget instances (Android)
Each widget instance stores its own board id (WIDGET-2). Images are kept per board, so two widgets on two boards
never share a file. "Hide on home screen" is a per-board choice on this device only: the widget then shows the board
name and no drawing. When the app learns that I left or was removed from a board, its widgets show "not on this board
anymore" instead of the old drawing.

## Why
- One function, called by the app, instead of a database trigger with `pg_net`: the function needs the caller's
  token for the writer check anyway, it is easy to test locally with a fake FCM endpoint, and a failed push is
  repeated naturally by the next pause or by the retry.
- Pushing only to devices with a widget for that board: fewer messages, and no drawing reaches a phone that never
  asked to show it.
- Signed URLs in the push: the Kotlin service has no Supabase session. 6 hours covers a sleeping phone; a later
  download fails and the widget keeps its last good image (widget rule 4).

## Limits
- The throttle state lives in the database row; two images from two members in the same second may both ask for a
  push, but only one gets `push: true` (row lock).
- iOS gets no push in Phase 5 (needs APNs and the paid Apple account, Gate B). Its widget shows the last image the
  app saved to the App Group.
- Windows has no widget; the pane is the board itself.
