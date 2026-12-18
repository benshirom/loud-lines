// Spike S1: the two painters, one for finished strokes and one for the live line.
// Owns only drawing to the canvas; the data lives in SpikeBoard.
// Used by s1_main.dart. Throwaway code for Phase 1 only.

import 'package:flutter/widgets.dart';

import 'spike_board.dart';

/// Paints finished strokes, as vector paths or as the baked image.
/// It sits in its own RepaintBoundary, so it repaints only when a stroke finishes.
class FinishedPainter extends CustomPainter {
  FinishedPainter(this.board) : super(repaint: board.finishedVersion);

  final SpikeBoard board;

  @override
  void paint(Canvas canvas, Size size) {
    final image = board.baked;
    if (board.mode == RenderMode.bakedImage && image != null) {
      canvas.save();
      canvas.scale(1 / board.pixelRatio);
      canvas.drawImage(image, Offset.zero, Paint());
      canvas.restore();
      return;
    }
    for (final stroke in board.finished) {
      canvas.drawPath(stroke.finishedPath, Paint()..color = stroke.color);
    }
  }

  @override
  bool shouldRepaint(FinishedPainter oldDelegate) => false;
}

/// Paints only the line under the finger, on every new point.
class LivePainter extends CustomPainter {
  LivePainter(this.board) : super(repaint: board.liveVersion);

  final SpikeBoard board;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = board.live;
    if (stroke == null) return;
    canvas.drawPath(
      stroke.buildPath(isComplete: false),
      Paint()..color = stroke.color,
    );
  }

  @override
  bool shouldRepaint(LivePainter oldDelegate) => false;
}
