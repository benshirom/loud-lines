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

4 runs each. Baking one finished line took at most 0.68 ms. Evidence: `docs/evidence/phase-1/s1-android-*.json`.

## Costs and open points
- Undo, erase and clear must rebuild the image from the stroke list. That cost is not measured yet.
- The image uses memory: about 1080 x 1755 x 4 bytes = 7.6 MB on this phone.
- Windows is not measured yet.
- The package declares `uses-material-design: true`; Flutter prints a warning only. No Material code is used.
