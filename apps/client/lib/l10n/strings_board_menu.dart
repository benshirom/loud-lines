// Texts of the board page's step 10 parts: the new menu items, the view-only note, photo errors and
// the read-only page of an earlier board page. Hebrew and English.
// Owns wording only. Used by board_screen.dart, page_view_screen.dart and app.dart.

import 'strings.dart';

/// Board page texts added in Phase 4 step 10.
extension BoardMenuStrings on Strings {
  bool get _he => language == AppLanguage.he;

  String get menuBoards => _he ? 'הלוחות שלי' : 'My boards';
  String get menuMembers => _he ? 'מי על הלוח' : 'People on the board';
  String get menuHistory => _he ? 'דפים קודמים' : 'Earlier pages';
  String get menuAddText => _he ? 'הוספת טקסט' : 'Add text';
  String get menuAddPhoto => _he ? 'הוספת תמונה' : 'Add a photo';

  String get viewOnlyNote => _he
      ? 'צפייה בלבד: התוכנית של בעלי הלוח לא כוללת אותו כרגע.'
      : 'View only: the owner\'s plan does not cover this board right now.';
  String get photoNeedsNetwork => _he
      ? 'אפשר להוסיף תמונה רק עם חיבור לרשת'
      : 'Adding a photo needs a connection';
  String get photoFailed => _he
      ? 'לא הצלחנו לשים את התמונה על הלוח'
      : 'Could not put the photo on the board';
  String get boardGone => _he
      ? 'הלוח הזה כבר לא ברשימה שלך'
      : 'This board is no longer on your list';
  String get pageLoadFailed => _he
      ? 'לא הצלחנו לפתוח את הדף. צריך חיבור לרשת.'
      : 'Could not open the page. It needs a connection.';

  String pageViewTitle(int number) => _he ? 'דף $number' : 'Page $number';
  String get pageViewNote => _he
      ? 'דף קודם: אפשר להסתכל, אי אפשר לשנות'
      : 'An earlier page: look, but no changes';
  String get pageViewEmpty => _he ? 'הדף הזה היה ריק' : 'This page was empty';
}
