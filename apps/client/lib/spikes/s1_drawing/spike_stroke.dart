// Spike S1: one freehand stroke and how it turns into a filled outline path.
// Owns the stroke data and the outline math (via perfect_freehand).
// Used by spike_board.dart and the painters. Throwaway code for Phase 1 only.

import 'dart:ui';

import 'package:perfect_freehand/perfect_freehand.dart';

/// A freehand line: its input points, color and base width.
class SpikeStroke {
  SpikeStroke({required this.color, required this.size});

  final Color color;
  final double size;
  final List<PointVector> points = <PointVector>[];

  Path? _finishedPath;

  /// Adds one input point to the line.
  void add(Offset point) {
    points.add(PointVector(point.dx, point.dy));
    _finishedPath = null;
  }

  /// The outline of the finished line. Computed once and kept.
  Path get finishedPath => _finishedPath ??= buildPath(isComplete: true);

  /// Builds the filled outline. A line still being drawn uses isComplete false,
  /// so its end trails slightly behind the finger, as perfect_freehand intends.
  Path buildPath({required bool isComplete}) {
    final outline = getStroke(
      points,
      options: StrokeOptions(
        size: size,
        thinning: 0.6,
        smoothing: 0.5,
        streamline: 0.5,
        simulatePressure: true,
        isComplete: isComplete,
      ),
    );
    return outlineToPath(outline);
  }
}

/// Turns outline points into a smooth closed path, using the midpoint
/// between neighbors as curve ends so the edge has no corners.
Path outlineToPath(List<Offset> outline) {
  final path = Path();
  if (outline.isEmpty) return path;
  if (outline.length < 3) {
    path.addOval(Rect.fromCircle(center: outline.first, radius: 1));
    return path;
  }
  final first = outline.first;
  final second = outline[1];
  path.moveTo((first.dx + second.dx) / 2, (first.dy + second.dy) / 2);
  for (var i = 1; i < outline.length; i++) {
    final current = outline[i];
    final next = outline[(i + 1) % outline.length];
    path.quadraticBezierTo(
      current.dx,
      current.dy,
      (current.dx + next.dx) / 2,
      (current.dy + next.dy) / 2,
    );
  }
  path.close();
  return path;
}
