// Design tokens for direction A "sign painter": colors, sizes, borders and motion.
// Owns every raw design value; screens and components never write a hex color or size.
// Used by all files in lib/design, lib/screens and lib/line.

import 'dart:ui';

/// The five inks of direction A. Flat colors only: no gradients, no shadows.
abstract final class Ink {
  /// Warm paper, the board and page background.
  static const Color paper = Color(0xFFF2EBDD);

  /// Black ink for text, borders and icons.
  static const Color black = Color(0xFF141414);

  /// Loud signal red: the first person's line and the invite page.
  static const Color red = Color(0xFFE63B2E);

  /// Signal blue: the second person's line and "is drawing" tags.
  static const Color blue = Color(0xFF1F4FD8);

  /// Pure white, only for text on blue.
  static const Color white = Color(0xFFFFFFFF);

  /// Every line color a person can get, in the order they join a board.
  static const List<Color> lineColors = <Color>[red, blue, black];
}

/// Spacing steps. Use these instead of free numbers.
abstract final class Space {
  static const double xs = 4;
  static const double s = 8;
  static const double m = 14;
  static const double l = 22;
  static const double xl = 32;
}

/// Sizes that matter for touch and for the sign-painter look.
abstract final class Sizes {
  /// Minimum touch target (A11Y-1): 48 logical pixels on every side.
  static const double touch = 48;

  /// Width of a painted sign border, used on bars, panels and swatches.
  static const double border = 3;

  /// Diameter of a pen color swatch in the tool bar.
  static const double swatch = 40;

  /// Diameter of a person dot in the board header.
  static const double personDot = 28;

  /// Height of the main call-to-action bar.
  static const double actionBar = 56;
}

/// Motion rules. Short and direct, like a brush stroke; never bouncy.
abstract final class Motion {
  /// Small state changes: a swatch gets selected, a tag appears.
  static const Duration quick = Duration(milliseconds: 120);

  /// Panels and screens sliding in.
  static const Duration panel = Duration(milliseconds: 220);

  /// How long an "is drawing" tag stays after the friend lifts the pen.
  static const Duration drawingTagHold = Duration(milliseconds: 1200);
}
