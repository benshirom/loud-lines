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
  String get menuClearBoard => _he ? 'ניקוי הלוח' : 'Clear the board';
  String get clearNeedsNetwork =>
      _he ? 'אפשר לנקות רק עם חיבור לרשת' : 'Clearing needs a connection';
  String get clearRefused =>
      _he ? 'אי אפשר לנקות את הלוח הזה' : 'This board cannot be cleared';

  String get lineLabTitle => _he ? 'מעבדת קווים' : 'Line lab';
  String get lineLabHint => _he
      ? 'ציירו בכל שורה. כל אדם מקבל קו עם אופי משלו.'
      : 'Draw on each row. Every person gets a line with its own character.';
  String get replay => _he ? 'נגן שוב' : 'Play again';
  String get styleBrush => _he ? 'מכחול' : 'Brush';
  String get styleFineLiner => _he ? 'עט דק' : 'Fine liner';
  String get styleMarker => _he ? 'טוש' : 'Marker';

  /// Screen reader text for the line style switch in the tool bar.
  String lineStyleLabel(String style) => _he
      ? 'סגנון הקו: $style. הקשה מחליפה'
      : 'Line style: $style. Tap to change';

  // Welcome and account screens.
  String get welcomeSign => _he ? 'בואו\nלצייר' : 'Come\ndraw';
  String get nameLabel => _he ? 'איך קוראים לך?' : 'Your name';
  String get startDrawing => _he ? 'מתחילים לצייר' : 'Start drawing';
  String get nameNeeded => _he ? 'כתבו שם כדי להתחיל' : 'Write a name to start';
  String get haveAccount =>
      _he ? 'כבר יש לי חשבון' : 'I already have an account';
  String get back => _he ? 'חזרה' : 'Back';
  String get emailLabel => _he ? 'אימייל' : 'Email';
  String get emailNeeded =>
      _he ? 'כתבו כתובת אימייל' : 'Write an email address';
  String get sendCode => _he ? 'שלחו לי קוד' : 'Send me a code';
  String get codeLabel => _he ? 'קוד בן 6 ספרות' : '6-digit code';
  String get codeNeeded =>
      _he ? 'כתבו את הקוד מהאימייל' : 'Write the code from the email';
  String get codeSentNote =>
      _he ? 'שלחנו קוד לאימייל שלכם' : 'We sent a code to your email';
  String get signIn => _he ? 'כניסה' : 'Sign in';
  String get errBadCode => _he
      ? 'הקוד שגוי או שפג תוקפו. נסו שוב או בקשו קוד חדש.'
      : 'The code is wrong or has expired. Try again or ask for a new one.';
  String get errNoAccount =>
      _he ? 'אין חשבון עם האימייל הזה.' : 'There is no account for that email.';
  String get errNetwork => _he
      ? 'אין חיבור לרשת. בדקו את החיבור ונסו שוב.'
      : 'No connection. Check your network and try again.';
  String get errGeneric =>
      _he ? 'משהו השתבש. נסו שוב.' : 'Something went wrong. Try again.';

  String get accountTitle => _he ? 'החשבון שלי' : 'My account';
  // The boards are on the server; what only this device has is the guest's sign-in.
  String get guestNote => _he
      ? 'כאורח, רק המכשיר הזה פותח את הלוחות שלכם. חברו חשבון כדי לא לאבד אותם.'
      : 'As a guest, only this device can open your boards. Link an account to keep them.';
  String get keepBoards => _he ? 'לשמור את הלוחות שלי' : 'Keep my boards';
  String get linked => _he ? 'החשבון חובר' : 'Account linked';
  String get emailHasAccountNote => _he
      ? 'לאימייל הזה כבר יש חשבון. הלוחות שלכם יכולים לעבור אליו, שום דבר לא נמחק.'
      : 'This email already has an account. Your boards can move there; nothing is deleted.';
  String get moveBoards =>
      _he ? 'להעביר את הלוחות שלי לשם' : 'Move my boards there';
  String get confirmCode => _he ? 'אישור' : 'Confirm';
  String get moveNotFinished => _he
      ? 'נכנסתם לחשבון, אבל הלוחות עוד לא עברו. נסו שוב.'
      : 'You are signed in, but your boards have not moved yet. Try again.';
  String get tryAgain => _he ? 'לנסות שוב' : 'Try again';
  String get moveRestart => _he
      ? 'ההעברה לקחה יותר מדי זמן. הלוחות שלכם במקום. התחילו שוב.'
      : 'The move took too long. Your boards are safe. Please start again.';
  String boardsMoved(int n) => _he
      ? (n == 1 ? 'לוח אחד הועבר' : 'הועברו $n לוחות')
      : (n == 1 ? '1 board moved' : '$n boards moved');
  String get continueGoogle => _he ? 'המשך עם Google' : 'Continue with Google';
  String get continueApple => _he ? 'המשך עם Apple' : 'Continue with Apple';
  // Hebrew without gender: "the account" instead of "signed in as".
  String get signedInAs => _he ? 'החשבון' : 'Signed in as';
  String get menuAccount => _he ? 'החשבון שלי' : 'My account';
  String get exportData => _he ? 'ייצוא הנתונים שלי' : 'Export my data';
  // Support and app updates (Phase 6).
  String get contactSupport => _he ? 'פנייה לתמיכה' : 'Contact support';
  String get supportLabel => _he ? 'מה קרה?' : 'What happened?';
  String get supportSend => _he ? 'שליחה' : 'Send';
  String get supportNote => _he
      ? 'נצרף את סוג המכשיר, גרסת האפליקציה והשפה, כדי שיהיה קל לעזור.'
      : 'We add your device type, app version and language, so it is easier to help.';
  String get supportSent => _he
      ? 'הפנייה נשלחה. נחזור אליכם בהקדם.'
      : 'Message sent. We will get back to you soon.';
  String get supportEmpty =>
      _he ? 'כתבו כמה מילים קודם.' : 'Write a few words first.';
  String get supportTooMany => _he
      ? 'שלחתם 5 פניות היום. אפשר לשלוח שוב מחר.'
      : 'You sent 5 messages today. You can send more tomorrow.';
  String get blockedPeople => _he ? 'אנשים שחסמתם' : 'People you blocked';
  String get blockedNone =>
      _he ? 'לא חסמתם אף אחד.' : 'You have not blocked anyone.';
  String get unblock => _he ? 'ביטול חסימה' : 'Unblock';
  String unblockedDone(String name) => _he
      ? 'החסימה של $name בוטלה. אפשר להזמין אותם שוב.'
      : '$name is unblocked. You can invite them again.';
  String unblockLabel(String name) =>
      _he ? 'ביטול חסימה של $name' : 'Unblock $name';
  String get updateTitle => _he ? 'צריך לעדכן' : 'Update needed';
  String get updateBody => _he
      ? 'הגרסה הזו של Loud Lines ישנה מדי. עדכנו את האפליקציה כדי להמשיך לצייר.'
      : 'This version of Loud Lines is too old. Update the app to keep drawing.';
  String get exportReady => _he
      ? 'הנתונים מוכנים לשמירה או לשליחה'
      : 'Your data is ready to save or send.';
  String exportSaved(String path) =>
      _he ? 'נשמר ב-\u2066$path\u2069' : 'Saved to $path';
  String get signOut => _he ? 'יציאה' : 'Sign out';
  String get signOutGuestWarn => _he
      ? 'אורח שיוצא מאבד את הגישה ללוחות שלו. לצאת?'
      : 'A guest who signs out loses access to their boards. Sign out?';
  String get deleteAccount => _he ? 'מחיקת החשבון שלי' : 'Delete my account';
  String get deleteWarn => _he
      ? 'זה מוחק את החשבון. לוחות משותפים עוברים לחבר הוותיק ביותר בהם; לוחות שרק אתם משתמשים בהם נמחקים. אי אפשר לבטל.'
      : 'This deletes your account. Boards you share go to the longest-standing member; boards only you use are deleted. This cannot be undone.';
  String get yes => _he ? 'כן' : 'Yes';
  String get no => _he ? 'לא' : 'No';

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
