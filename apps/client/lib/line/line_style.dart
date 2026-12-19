// Line personalities: how one person's line looks and moves (weight, taper, steadiness).
// Owns the presets and their mapping to perfect_freehand options.
// Used by ink_stroke.dart, the board and the line lab screen.

import 'dart:math' as math;
import 'dart:ui';

import 'package:perfect_freehand/perfect_freehand.dart';

import '../design/tokens.dart';

/// How much real pen pressure changes the width (0 none, 1 from nothing to double).
const double penThinning = 0.7;

/// A pen's base width as a share of the style's width. A pen tip is fine and pressure adds
/// width back, so the same style is thinner with the S Pen than with a finger (S1 check).
const double penSizeShare = 0.7;

/// One person's line: color plus the shape rules of their pen.
class LineStyle {
  const LineStyle({
    required this.name,
    required this.color,
    required this.size,
    required this.thinning,
    required this.streamline,
    required this.taperStart,
    required this.taperEnd,
    this.pace = 1,
  });

  /// Short English id, used in tests and the line lab.
  final String name;
  final Color color;

  /// Base width in logical pixels.
  final double size;

  /// How much speed thins the line: 0 is even, 1 is very thin when fast.
  final double thinning;

  /// How steady the line is: higher removes more hand shake.
  final double streamline;

  /// Taper length at the start and end in logical pixels; 0 means a round cap.
  final double taperStart;
  final double taperEnd;

  /// How slowly this person tends to draw: 1 is normal, above 1 is slower.
  /// Used for sample lines in the line lab; real lines keep their own timing.
  final double pace;

  /// The same style in another color, for a person who picks a different pen.
  LineStyle withColor(Color newColor) => LineStyle(
    name: name,
    color: newColor,
    size: size,
    thinning: thinning,
    streamline: streamline,
    taperStart: taperStart,
    taperEnd: taperEnd,
    pace: pace,
  );

  /// The perfect_freehand options for this style. With [realPressure] (a pen
  /// such as the S Pen) the width follows how hard the pen presses, not its
  /// speed, a light touch gives a clearly thin line, and the base width is thinner.
  StrokeOptions options({
    required bool isComplete,
    bool realPressure = false,
  }) => StrokeOptions(
    size: realPressure ? size * penSizeShare : size,
    thinning: realPressure ? math.max(thinning, penThinning) : thinning,
    smoothing: 0.6,
    streamline: streamline,
    simulatePressure: !realPressure,
    start: StrokeEndOptions.start(customTaper: taperStart),
    end: StrokeEndOptions.end(customTaper: taperEnd),
    isComplete: isComplete,
  );
}

/// The three personalities of direction A. Each person on a board gets one.
abstract final class LineStyles {
  /// A loaded sign brush: bold, thins a little when fast, tapers out at the end.
  /// Ben's phone check (2026-12-18): thinner and less tied to speed than first tried.
  static const LineStyle brush = LineStyle(
    name: 'brush',
    color: Ink.red,
    size: 12,
    thinning: 0.35,
    streamline: 0.45,
    taperStart: 10,
    taperEnd: 48,
    pace: 1.4,
  );

  /// A fine liner: thin, even and very steady, with round ends.
  static const LineStyle fineLiner = LineStyle(
    name: 'fine liner',
    color: Ink.blue,
    size: 6,
    thinning: 0.15,
    streamline: 0.7,
    taperStart: 0,
    taperEnd: 0,
    pace: 0.7,
  );

  /// A flat marker: medium, even width, a bit of hand shake left in.
  static const LineStyle marker = LineStyle(
    name: 'marker',
    color: Ink.black,
    size: 11,
    thinning: 0,
    streamline: 0.35,
    taperStart: 0,
    taperEnd: 0,
  );

  /// All presets, in the order people join a board.
  static const List<LineStyle> all = <LineStyle>[brush, fineLiner, marker];

  /// The stored key of a style (operations and profiles.line_style): brush, fineLiner or marker.
  static String keyOf(LineStyle style) => switch (style.name) {
    'fine liner' => 'fineLiner',
    'marker' => 'marker',
    _ => 'brush',
  };

  /// The style for a stored key; unknown keys draw as the brush.
  static LineStyle fromKey(String? key) => switch (key) {
    'fineLiner' => fineLiner,
    'marker' => marker,
    _ => brush,
  };
}
