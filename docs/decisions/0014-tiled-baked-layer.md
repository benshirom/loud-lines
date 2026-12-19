# 0014: Tiled baked layer and the S Pen width

Status: accepted (Phase 4 step 8, 2026-12-19)

## Context
Decision 0003 (S1) showed two problems:
- The board paints every line as a vector path on every frame.
- One baked image of the whole board fixes drawing (PERF-1), but rebuilding that image for undo or
  erase freezes the line for about 80 ms on the phone.

Until step 8, the real board (`BoardView`) still painted every finished line on every finger move.
S1 also found that the S Pen line was too thick.

## Decision
- `lib/board/tile_layer.dart` (`TileLayer`) splits the board into tiles of 0.125 board widths
  (8 across, 13 down). Each tile is one image in device pixels that holds its photos and finished lines.
- On every model change, `BoardView` hands the line list to `TileLayer.sync`, which compares the
  lists by object identity:
  - New lines at the end are drawn on top of each tile's current image at once. This is cheap:
    the old image plus one line.
  - Any other change (undo, erase, a friend's change, a new order) queues only the tiles under the
    changed lines.
  - A photo that moves, comes, goes or finishes loading queues the tiles under it.
  - A new board size draws every tile at once, so the first frame is complete.
- After each frame, at most 2 queued tiles are drawn again from their lines (`rebuildsPerFrame`).
  Until then, a tile shows its old image for a frame or two.
- Images are made with `Picture.toImageSync`. The UI thread only records drawing commands, and the
  raster thread makes the pixels before the next frame that uses them.
- The view has two layers, each in its own RepaintBoundary:
  - The baked layer (tiles, texts and the board edge) repaints only when the tiles change.
  - The live layer (my line, friends' lines, the arriving demo line) repaints on every move.
- Pen: real pressure was already used for stylus input. The base width for a pen is now 0.7 of the
  style's width (`penSizeShare`).

## Rejected first try
Tiles of 0.25 with async `Picture.toImage`, and changed tiles painted as vectors until ready. On the
phone: up to 10 dropped refreshes per undo, because making the image blocked the UI thread for about
15 ms and the vector tile cost raster time on every frame (docs/ATTEMPTS.md, 2026-12-19).

## Results on Ben's phone (S25 Ultra, 120 Hz, 2,000 lines, 2026-12-19)
- PERF-1: 1203 frames in 10 s, 100% within 16.7 ms (and 8.3 ms), 0 dropped refreshes.
- PERF-3: 10 undos and 10 friend erases while drawing; 0 dropped refreshes after each one. Longest UI
  time of one change: 5.6 ms.
- PERF-2: 3 cold starts 491, 498 and 491 ms to the first painted board (demo build).
- Evidence: `docs/evidence/phase-4/perf-board-android-20261219-021638.*` and `perf2-android-20261219-021638.json`.

## Evals
- `evals/perf_board_android.ps1` builds `lib/perf/board_perf_main.dart`: the real `BoardView` on a
  2,000-line page, with a fake finger drawing.
  - It measures PERF-1 (10 s of drawing).
  - It measures PERF-3 twice: 10 undos, then 10 removals of an old line (as a friend's erase arrives),
    each half a second apart while drawing. It counts dropped refreshes in the 400 ms after each one,
    and passes when no change drops more than 2.
  - Then it times 3 cold starts of the app with `am start -W` (PERF-2).
- `FrameRecorder` and `AutoDrawer` moved from the S1 spike to `lib/perf/`.

## Costs and limits
- Memory: 104 tiles of about 135 x 135 device pixels on the phone, about 7.6 MB for the current images.
  Each image drawn on top keeps the image under it alive, so a tile is drawn again from its lines after
  12 on-top lines (`maxOnTop`, close review C1): at most about 13 images per tile. A big Windows pane uses more.
- Texts are painted over the tiles in the same layer; its painter repaints when the texts change (review M1).
- Tiles meet at fractional pixel positions. In the phone screenshot, no edges show; not checked
  by eye on Windows.
- After an undo or erase, a far-reaching change (many tiles) shows its old tiles for a few frames:
  2 tiles per frame, 120 frames per second.
- PERF-2 is measured on the app without server settings, which opens on the demo board. A signed-in
  start that opens a remembered board also waits for the network, and is not measured.

## Mouse width (Ben's Windows check, 2026-12-19)
Ben found mouse lines on Windows a bit thick: a mouse had the full base width, with the width set by
speed. Now a mouse line stores an even pressure of 0.5 on every point (`mousePressure` in
`board_view.dart`). So it is drawn like a pen line at a medium press: 0.7 of the base width, even
along the line. The pressure travels with the points, so friends see the same line, and the stored
data does not change. A finger keeps its speed-based width.
