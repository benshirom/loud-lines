// One line on the board: its points with timing, its style, and its filled outline.
// Owns the outline math and the "partly arrived" outline used when a friend's line plays in.
// Used by the board model, board_view.dart, the line lab and the pen samples.

import 'dart:ui';

import 'package:perfect_freehand/perfect_freehand.dart';

import 'line_style.dart';

/// One input point in board space with its time in ms from the line start.
/// Both axes are in board widths (x 0..1; y 0..height/width), so lines never stretch.
class InkPoint {
  const InkPoint(this.x, this.y, this.ms, [this.pressure]);

  final double x;
  final double y;
  final int ms;

  /// Real pen pressure from 0 to 1, or null for a finger or mouse.
  final double? pressure;
}

/// A line drawn by one person. Points are kept in board space, so the same line
/// fits a phone, a widget or the Windows pane.
class InkStroke {
  InkStroke({required this.style, required this.author, this.id});

  final LineStyle style;

  /// The board item id when the line comes from the sync engine; null in the demo.
  final String? id;

  /// The id of the person who drew it.
  final String author;
  final List<InkPoint> points = <InkPoint>[];

  Path? _cachedPath;
  Size? _cachedSize;

  /// True if the line was drawn with a pen that reports pressure.
  bool get hasPressure => points.isNotEmpty && points.first.pressure != null;

  /// How long the line took to draw, in ms.
  int get durationMs => points.isEmpty ? 0 : points.last.ms;

  /// Adds one point. Clears the cached outline.
  void add(InkPoint point) {
    points.add(point);
    _cachedPath = null;
  }

  /// The full outline at [size]. Computed once per size and kept.
  Path fullPath(Size size, {bool isComplete = true}) {
    if (!isComplete) return _build(size, points.length, isComplete: false);
    if (_cachedPath != null && _cachedSize == size) return _cachedPath!;
    _cachedSize = size;
    return _cachedPath = _build(size, points.length, isComplete: true);
  }

  /// The outline of the part drawn in the first [ms] milliseconds, for play-in.
  Path partialPath(Size size, int ms) {
    var count = 0;
    while (count < points.length && points[count].ms <= ms) {
      count++;
    }
    return _build(size, count, isComplete: count == points.length);
  }

  /// Where the pen was at [ms], in pixels; null before the first point.
  Offset? tipAt(Size size, int ms) {
    InkPoint? last;
    for (final p in points) {
      if (p.ms > ms) break;
      last = p;
    }
    return last == null
        ? null
        : Offset(last.x * size.width, last.y * size.width);
  }

  /// Builds the filled outline from the first [count] points.
  Path _build(Size size, int count, {required bool isComplete}) {
    final input = <PointVector>[
      for (var i = 0; i < count; i++)
        PointVector(
          points[i].x * size.width,
          points[i].y * size.width,
          points[i].pressure,
        ),
    ];
    return outlineToPath(
      getStroke(
        input,
        options: style.options(
          isComplete: isComplete,
          realPressure: hasPressure,
        ),
      ),
    );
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
