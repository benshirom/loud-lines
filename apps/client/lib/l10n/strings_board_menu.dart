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
  String get lineRefused => _he
      ? 'השינוי האחרון לא נשמר: הלוח לצפייה בלבד, או שכבר לא הייתם עליו.'
      : 'The last change was not saved: the board is view only, or you are no longer on it.';
  String get textNotAdded => _he
      ? 'אי אפשר להוסיף טקסט ללוח הזה עכשיו'
      : 'Text cannot be added to this board right now';

  /// Screen reader text for the people dots: who else is on the board now.
  String peopleOnBoard(List<String> names) {
    if (names.isEmpty) {
      return _he ? 'על הלוח: רק אני' : 'On the board: only you';
    }
    final list = names.join(', ');
    return _he ? 'על הלוח: אני ו$list' : 'On the board: you and $list';
  }

  String pageViewTitle(int number) => _he ? 'דף $number' : 'Page $number';
  String get pageViewNote => _he
      ? 'דף קודם: אפשר להסתכל, אי אפשר לשנות'
      : 'An earlier page: look, but no changes';
  String get pageViewEmpty => _he ? 'הדף הזה היה ריק' : 'This page was empty';
}
