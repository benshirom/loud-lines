// Text styles for direction A: tall condensed sign letters plus a plain text face.
// Owns font families, weights and sizes; screens pick a style here by role.
// Used by components and screens. Fonts and licenses: docs/decisions/0009-direction-a-sign-painter.md.

import 'package:flutter/widgets.dart';

import 'tokens.dart';

/// The two font families. Both draw Hebrew and Latin and use the OFL license.
abstract final class Fonts {
  /// Display face: tall condensed letters like hand-painted shop signs.
  static const String display = 'Karantina';

  /// Text face: calm and readable at small sizes.
  static const String text = 'Rubik';
}

/// Text styles by role. Sizes are logical pixels before the user's text scale.
/// Rubik is one variable font file, so its weight is also set as a font variation.
abstract final class TextStyles {
  /// Huge sign words on empty and invite pages ("פשוט לצייר").
  static const TextStyle sign = TextStyle(
    fontFamily: Fonts.display,
    fontWeight: FontWeight.w700,
    fontSize: 68,
    height: 0.9,
    color: Ink.black,
  );

  /// The board name in the header.
  static const TextStyle title = TextStyle(
    fontFamily: Fonts.display,
    fontWeight: FontWeight.w700,
    fontSize: 32,
    height: 1,
    color: Ink.black,
  );

  /// Invite codes: big, spaced and always left to right. The text face, not the
  /// sign face, so 7, 2, Q and M can never be misread.
  static const TextStyle code = TextStyle(
    fontFamily: Fonts.text,
    fontWeight: FontWeight.w700,
    fontVariations: <FontVariation>[FontVariation('wght', 700)],
    fontSize: 44,
    height: 1.1,
    letterSpacing: 4,
    color: Ink.black,
  );

  /// Normal reading text.
  static const TextStyle body = TextStyle(
    fontFamily: Fonts.text,
    fontWeight: FontWeight.w400,
    fontVariations: <FontVariation>[FontVariation('wght', 400)],
    fontSize: 16,
    height: 1.4,
    color: Ink.black,
  );

  /// Small labels on tags and panels. Medium weight, so it stays readable.
  static const TextStyle label = TextStyle(
    fontFamily: Fonts.text,
    fontWeight: FontWeight.w500,
    fontVariations: <FontVariation>[FontVariation('wght', 500)],
    fontSize: 14,
    height: 1.2,
    color: Ink.black,
  );

  /// Text on the main action bar.
  static const TextStyle action = TextStyle(
    fontFamily: Fonts.text,
    fontWeight: FontWeight.w700,
    fontVariations: <FontVariation>[FontVariation('wght', 700)],
    fontSize: 18,
    height: 1.2,
    color: Ink.paper,
  );
}
