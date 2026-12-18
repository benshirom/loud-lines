# 0003: Stroke outline with perfect_freehand, finished strokes in a baked image

Date: 2026-12-18. Status: accepted for the spike; confirm at Gate A.

## Decision
- Stroke shape: `perfect_freehand` 2.5.2+1 (MIT, Steve Ruiz). It turns input points into a filled
  outline with simulated pressure. Pure Dart, so it works the same on Android, iOS and Windows.
- Rendering: the line under the finger is drawn as a vector path every frame. When a line ends,
  it is drawn once into one image of the board ("baked"). Each frame draws only that image plus
  the live line.

## Why (measured, spike S1, Ben's S25 Ultra, 120 Hz, profile build, page of 2,000 strokes)
| Method | fps | p95 slower thread | Frames within 16.7 ms | Dropped refreshes in 10 s |
|---|---|---|---|---|
| Vector paths every frame | 43.6 to 44.1 | 23.5 to 24.1 ms | 0% | 762 to 767 |
| Baked image | 118.7 to 118.9 | 0.93 to 1.07 ms | 100% | 13 to 15 |

4 runs each. Baking one finished line took at most 0.68 ms in these runs (1.07 ms in later runs) of UI-thread time; the GPU work of `toImageSync` is not in that number, and is covered only by the overall frame numbers (max gap 16.65 ms). Evidence: `docs/evidence/phase-1/s1-android-*.json`.

Windows (Ben's PC, window 1264 x 605 at pixel ratio 1.0, Flutter reports 50 Hz), 3 runs each:
| Method | fps | p95 slower thread | Frames within 16.7 ms | Dropped refreshes in 10 s |
|---|---|---|---|---|
| Vector paths every frame | 15.2 to 15.3 | 67.2 to 68.1 ms | 0% | 347 to 350 |
| Baked image | 52.6 to 61.0 | 3.56 to 4.39 ms | 100% | 0 |

The fps above 50 suggests the screen is really 60 Hz; with a 60 Hz period the largest gap
(21.7 ms) still counts as 0 dropped. Evidence: `docs/evidence/phase-1/s1-windows-*.json`.

Ben drew on the phone with his finger (2026-12-18): "touch and look are excellent".

## Rebuild cost (measured 2026-12-18)
Undo, erase and a friend's change to an old stroke mean rebuilding the image from all strokes.
Measured: 5 full rebuilds of a ~2,030-stroke page, 0.5 s apart, while the fake finger keeps drawing.

| Device | UI thread per rebuild | Longest gap between frames | Dropped refreshes (5 rebuilds) |
|---|---|---|---|
| Phone (3 runs) | 8.9 to 9.5 ms | 74.9 to 83.2 ms | 43 to 51 |
| Windows (2 runs) | 8.1 to 8.4 ms | 104 to 120 ms | 18 to 20 |

So one full rebuild freezes the line for about 80 ms on the phone and 100+ ms on Windows. Most of it
is raster work outside the frame timings, which is why it shows only as dropped refreshes.
PERF-1 (drawing) still passes; this is a separate cost, and on a shared board a friend's undo would
make my own line stutter.

Consequence for Phase 4 (to prove there, with a new eval):
- Never rebuild the whole board in one go. Split the board into tiles and rebuild only the tiles a
  changed stroke touches, or keep the newest strokes in a separate small layer so that undo of your
  own last action does not touch the big image.
- Any rebuild that is still large runs off the frame path: keep showing the old image and swap when
  the new one is ready.
- Proposed eval PERF-3: undo or erase on a 2,000-stroke page drops at most 2 refreshes while drawing.

## Costs and open points
- The image uses memory: about 1080 x 1755 x 4 bytes = 7.6 MB on this phone. A full-screen pane on a
  4K screen would be about 33 MB and slower to draw; Windows was measured only in a small window.
- S Pen: the spike ignores real pen pressure (width is simulated from speed) and uses one base width,
  so a slow pen gives a thick line (Ben's check). Phase 4 must use real pressure for stylus input
  and a thinner base width for the pen.
- The package declares `uses-material-design: true`; Flutter prints a warning only. No Material code is used.
