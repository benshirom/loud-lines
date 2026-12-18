// Spike S1: the board state, with two ways to keep finished strokes on screen.
// Owns the stroke list, the line being drawn, and the baked image of finished strokes.
// Used by s1_main.dart and the painters. Throwaway code for Phase 1 only.

import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'spike_stroke.dart';

/// How finished strokes are drawn each frame.
enum RenderMode {
  /// Every finished stroke is drawn as a vector path on every frame.
  vectorPaths,

  /// Finished strokes are baked into one image; only the image is drawn.
  bakedImage,
}

/// Holds all strokes and tells the painters when to redraw.
class SpikeBoard {
  /// Bumps when the finished strokes change; the finished-strokes painter listens.
  final ValueNotifier<int> finishedVersion = ValueNotifier<int>(0);

  /// Bumps on every new point of the line being drawn; the live painter listens.
  final ValueNotifier<int> liveVersion = ValueNotifier<int>(0);

  final List<SpikeStroke> finished = <SpikeStroke>[];

  /// How long each end() took on the UI thread, in ms (includes baking).
  final List<double> strokeEndMs = <double>[];
  SpikeStroke? live;

  RenderMode mode = RenderMode.vectorPaths;
  ui.Image? baked;

  /// Board size in logical pixels and the device pixel ratio, set by the screen.
  Size size = Size.zero;
  double pixelRatio = 1;

  static const List<Color> palette = <Color>[
    Color(0xFFE63B2E),
    Color(0xFF1F4FD8),
    Color(0xFF111111),
    Color(0xFFF2B705),
    Color(0xFF0B8F5A),
    Color(0xFFD13FA0),
  ];

  /// Starts a new line at [point].
  void begin(Offset point) {
    live = SpikeStroke(
      color: palette[finished.length % palette.length],
      size: 10,
    )..add(point);
    liveVersion.value++;
  }

  /// Adds a point to the line being drawn.
  void extend(Offset point) {
    live?.add(point);
    liveVersion.value++;
  }

  /// Finishes the line being drawn and moves it to the finished strokes.
  void end() {
    final stroke = live;
    if (stroke == null) return;
    final watch = Stopwatch()..start();
    live = null;
    finished.add(stroke);
    if (mode == RenderMode.bakedImage) _bakeOne(stroke);
    strokeEndMs.add(watch.elapsedMicroseconds / 1000);
    liveVersion.value++;
    finishedVersion.value++;
  }

  /// Switches the render mode and rebuilds the baked image if needed.
  void setMode(RenderMode newMode) {
    mode = newMode;
    _disposeBaked();
    if (mode == RenderMode.bakedImage) _bakeAll();
    finishedVersion.value++;
  }

  /// Removes every stroke.
  void clear() {
    finished.clear();
    strokeEndMs.clear();
    live = null;
    _disposeBaked();
    if (mode == RenderMode.bakedImage) _bakeAll();
    finishedVersion.value++;
    liveVersion.value++;
  }

  /// Adds [count] random scribbles, to test a busy page. Same seed, same page.
  void seed(int count) {
    final random = Random(1);
    for (var i = 0; i < count; i++) {
      final stroke = SpikeStroke(
        color: palette[i % palette.length],
        size: 4 + random.nextDouble() * 12,
      );
      var x = random.nextDouble() * size.width;
      var y = random.nextDouble() * size.height;
      for (var p = 0; p < 40; p++) {
        x = (x + random.nextDouble() * 24 - 12).clamp(0, size.width);
        y = (y + random.nextDouble() * 24 - 12).clamp(0, size.height);
        stroke.add(Offset(x, y));
      }
      stroke.finishedPath; // Compute the outline now, not during drawing.
      finished.add(stroke);
    }
    if (mode == RenderMode.bakedImage) {
      _disposeBaked();
      _bakeAll();
    }
    finishedVersion.value++;
  }

  /// Rebuilds the baked image from all strokes, as undo, erase or clear will,
  /// and returns the time it took on the UI thread in ms.
  double rebuildBaked() {
    final watch = Stopwatch()..start();
    _disposeBaked();
    _bakeAll();
    final ms = watch.elapsedMicroseconds / 1000;
    finishedVersion.value++;
    return ms;
  }

  /// Draws every finished stroke into a fresh image.
  void _bakeAll() {
    baked = _renderImage((canvas) {
      for (final stroke in finished) {
        canvas.drawPath(stroke.finishedPath, Paint()..color = stroke.color);
      }
    });
  }

  /// Draws one new stroke on top of the current image.
  void _bakeOne(SpikeStroke stroke) {
    final old = baked;
    baked = _renderImage((canvas) {
      if (old != null) {
        // The old image is in device pixels, so undo the logical-pixel scale.
        canvas.save();
        canvas.scale(1 / pixelRatio);
        canvas.drawImage(old, Offset.zero, Paint());
        canvas.restore();
      }
      canvas.drawPath(stroke.finishedPath, Paint()..color = stroke.color);
    });
    old?.dispose();
  }

  /// Records drawing commands in logical pixels and returns a device-pixel image.
  ui.Image? _renderImage(void Function(Canvas canvas) draw) {
    final width = (size.width * pixelRatio).ceil();
    final height = (size.height * pixelRatio).ceil();
    if (width == 0 || height == 0) return null;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(pixelRatio);
    draw(canvas);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(width, height);
    picture.dispose();
    return image;
  }

  void _disposeBaked() {
    baked?.dispose();
    baked = null;
  }
}
