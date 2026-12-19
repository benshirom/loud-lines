// Texts of the Windows pane bar (Phase 5 steps 7 and 8): move, keep on top, hide to the tray. Hebrew and English.
// Owns wording only. Used by screens/pane_bar.dart.

import 'strings.dart';

/// Pane bar texts.
extension PaneStrings on Strings {
  bool get _he => language == AppLanguage.he;

  String get paneMove => _he ? 'גרירה להזזת החלון' : 'Drag to move the window';
  String get paneKeepOnTop =>
      _he ? 'תמיד מעל חלונות אחרים' : 'Keep on top of other windows';
  String get paneClose => _he
      ? 'הסתרת החלון. Loud Lines נשאר באייקון ליד השעון'
      : 'Hide the window. Loud Lines stays in the tray by the clock';
}
