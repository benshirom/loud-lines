// All user-facing text in Hebrew and English, picked by the app language.
// Owns wording only; layout direction comes from the language (Hebrew is right to left).
// Used by every screen through Strings.of(context).

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// The languages the app speaks.
enum AppLanguage {
  he(TextDirection.rtl, Locale('he')),
  en(TextDirection.ltr, Locale('en'));

  const AppLanguage(this.direction, this.locale);

  final TextDirection direction;
  final Locale locale;
}

/// The texts of one language.
class Strings {
  const Strings._(this.language);

  final AppLanguage language;

  static const Strings he = Strings._(AppLanguage.he);
  static const Strings en = Strings._(AppLanguage.en);

  /// The strings for the language set higher in the tree.
  static Strings of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StringsScope>()?.strings ?? en;

  bool get _he => language == AppLanguage.he;

  String get boardName => _he ? 'הלוח שלנו' : 'Our board';
  String get emptyBoardSign => _he ? 'פשוט\nלצייר' : 'Just\ndraw';
  String get redPen => _he ? 'עט אדום' : 'Red pen';
  String get bluePen => _he ? 'עט כחול' : 'Blue pen';
  String get blackPen => _he ? 'עט שחור' : 'Black pen';
  String get eraseLine => _he ? 'מחק קו שלם' : 'Erase whole line';
  String get erasePart => _he ? 'מחק חלק מקו' : 'Erase part of a line';
  String get undo => _he ? 'ביטול הקו האחרון' : 'Undo last line';
  String get menu => _he ? 'עוד' : 'More';
  String get close => _he ? 'סגור' : 'Close';
  String get board => _he ? 'לוח ציור' : 'Drawing board';

  /// Screen reader text for the people dots in the header.
  String peopleHere(bool friendHere) => friendHere
      ? (_he
            ? 'על הלוח: אני ו$friendName'
            : 'On the board: you and $friendName')
      : (_he ? 'על הלוח: רק אני' : 'On the board: only you');

  /// The tag shown next to a friend's line while it arrives.
  // Hebrew uses "the line of", so the text needs no gender.
  String isDrawing(String name) => _he ? 'הקו של $name' : '$name is drawing';

  String get inviteSign =>
      _he ? 'תביאו\nמישהו\nלצייר' : 'Bring\nsomeone\nto draw';
  String get inviteCodeLabel => _he ? 'קוד הזמנה' : 'Invite code';
  String get sendLink => _he ? 'שלחו קישור' : 'Send a link';
  String get codeExpires =>
      _he ? 'הקוד פג בעוד 24 שעות' : 'The code expires in 24 hours';
  String get linkCopiedFake =>
      _he ? 'בגרסה הזו אין שליחה אמיתית' : 'This version sends nothing yet';

  String get menuInvite => _he ? 'הזמנה ללוח' : 'Invite to the board';
  String get menuLineLab => _he ? 'מעבדת קווים' : 'Line lab';
  String get menuLanguage => _he ? 'English' : 'עברית';
  String get menuClearFake => _he ? 'לוח ריק' : 'Empty board';
  String get menuReplayFake => _he ? 'עומר מצייר שוב' : 'Omer draws again';

  String get lineLabTitle => _he ? 'מעבדת קווים' : 'Line lab';
  String get lineLabHint => _he
      ? 'ציירו בכל שורה. כל אדם מקבל קו עם אופי משלו.'
      : 'Draw on each row. Every person gets a line with its own character.';
  String get replay => _he ? 'נגן שוב' : 'Play again';
  String get styleBrush => _he ? 'מכחול' : 'Brush';
  String get styleFineLiner => _he ? 'עט דק' : 'Fine liner';
  String get styleMarker => _he ? 'טוש' : 'Marker';

  /// Fake names for the Phase 2 demo board.
  String get friendName => _he ? 'עומר' : 'Omer';
}

/// Puts the current [Strings] into the tree.
class StringsScope extends InheritedWidget {
  const StringsScope({super.key, required this.strings, required super.child});

  final Strings strings;

  @override
  bool updateShouldNotify(StringsScope oldWidget) =>
      oldWidget.strings != strings;
}

/// Widget-level localizations for Hebrew and English: mostly the defaults,
/// with right-to-left text direction for Hebrew. Saves adding a package for two languages.
class AppWidgetsLocalizations extends DefaultWidgetsLocalizations {
  const AppWidgetsLocalizations(this.language);

  final AppLanguage language;

  /// Hands these localizations to WidgetsApp.
  static const LocalizationsDelegate<WidgetsLocalizations> delegate =
      _AppWidgetsDelegate();

  @override
  TextDirection get textDirection => language.direction;
}

/// Loads [AppWidgetsLocalizations] for "he" and "en".
class _AppWidgetsDelegate extends LocalizationsDelegate<WidgetsLocalizations> {
  const _AppWidgetsDelegate();

  /// True for the two app languages.
  @override
  bool isSupported(Locale locale) => AppLanguage.values.any(
    (l) => l.locale.languageCode == locale.languageCode,
  );

  /// Returns the localizations at once; nothing is loaded from disk.
  @override
  Future<WidgetsLocalizations> load(Locale locale) =>
      SynchronousFuture<WidgetsLocalizations>(
        AppWidgetsLocalizations(
          locale.languageCode == 'he' ? AppLanguage.he : AppLanguage.en,
        ),
      );

  @override
  bool shouldReload(_AppWidgetsDelegate old) => false;
}
