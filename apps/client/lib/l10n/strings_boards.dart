// Texts of the board list screen and the join screen, in Hebrew and English.
// Owns wording only; one extension on Strings so strings.dart stays small.
// Used by board_list_screen.dart and join_screen.dart.

import 'strings.dart';

/// Board list and join texts.
extension BoardStrings on Strings {
  bool get _he => language == AppLanguage.he;

  // Board list.
  String get blTitle => _he ? 'הלוחות שלי' : 'My boards';

  /// The plan line: how many boards I own out of how many the plan allows.
  String blPlanLine(int owned, int total) {
    if (_he) {
      return total == 1
          ? 'לוח $owned מתוך $total בתוכנית שלך'
          : '$owned מתוך $total לוחות בתוכנית שלך';
    }
    return total == 1
        ? '$owned of $total board on your plan'
        : '$owned of $total boards on your plan';
  }

  /// People on a board: "2 of 2 people".
  String blPeople(int count, int limit) {
    if (_he) {
      return limit == 1 ? '$count מתוך $limit אדם' : '$count מתוך $limit אנשים';
    }
    return limit == 1 ? '$count of $limit person' : '$count of $limit people';
  }

  String get blViewOnly => _he ? 'צפייה בלבד' : 'View only';
  String get blOpenNow => _he ? 'פתוח עכשיו' : 'Open now';
  String get blOwner => _he ? 'שלך' : 'Yours';
  String get blEmpty => _he ? 'עוד אין לוחות' : 'No boards yet';
  String get blKeepEditable =>
      _he ? 'להשאיר את הלוח הזה פתוח לציור' : 'Keep this one editable';
  String get blKeepExplain => _he
      ? 'לוח אחר עשוי לעבור לצפייה בלבד, כי התוכנית כוללת פחות לוחות.'
      : 'Another board may become view only, because the plan covers fewer boards.';
  String get blNewBoard => _he ? 'לוח חדש' : 'New board';
  String get blHaveCode => _he ? 'יש לי קוד' : 'I have a code';

  /// Shown when the plan has no room for one more board.
  String blPlanFull(int total) {
    if (_he) {
      return total == 1
          ? 'התוכנית שלכם כוללת מקום ללוח אחד. עזבו לוח או עברו לתוכנית גדולה יותר כדי ליצור עוד.'
          : 'התוכנית שלכם כוללת מקום ל-$total לוחות. עזבו לוח או עברו לתוכנית גדולה יותר כדי ליצור עוד.';
    }
    return total == 1
        ? 'Your plan has room for 1 board. Leave a board or move to a bigger plan to make another.'
        : 'Your plan has room for $total boards. Leave a board or move to a bigger plan to make another.';
  }

  /// Screen reader label of one board row.
  String blRowLabel(
    String name,
    int count,
    int limit, {
    required bool viewOnly,
    required bool openNow,
  }) {
    return <String>[
      name,
      blPeople(count, limit),
      if (viewOnly) blViewOnly,
      if (openNow) blOpenNow,
    ].join(', ');
  }

  // New board panel.
  String get blNameLabel => _he ? 'שם הלוח' : 'Board name';
  String get blNameNeeded => _he ? 'תנו שם ללוח' : 'Give the board a name';
  String get blMake => _he ? 'ליצור את הלוח' : 'Make the board';
  String get blCancel => _he ? 'ביטול' : 'Cancel';

  /// The name of a board kind with its size.
  String blKind(String kind, int maxMembers) {
    switch (kind) {
      case 'couple':
        return _he ? 'זוגי (2)' : 'Two people';
      case 'group':
        return _he
            ? 'קבוצה קטנה (עד $maxMembers)'
            : 'Small group (up to $maxMembers)';
      default:
        return _he ? 'פתוח (עד $maxMembers)' : 'Open (up to $maxMembers)';
    }
  }

  String get blNoRoom => _he
      ? 'התוכנית שלכם לא כוללת מקום ללוח נוסף מהסוג הזה'
      : 'Your plan has no room for another board of this kind';

  // Errors.
  String get blNeedsConnection =>
      _he ? 'צריך חיבור לרשת' : 'This needs a connection';
  String get blWrong =>
      _he ? 'משהו השתבש. נסו שוב.' : 'Something went wrong. Try again.';
  String get blLoading => _he ? 'טוענים…' : 'Loading…';

  // Join screen.
  String get joinTitle => _he ? 'הצטרפות ללוח' : 'Join a board';
  String get joinFieldLabel =>
      _he ? 'קוד הזמנה או קישור' : 'Invite code or link';
  String get joinHint => _he
      ? '8 אותיות וספרות, כמו K7Q4M2HX'
      : '8 letters and numbers, like K7Q4M2HX';
  String get joinButton => _he ? 'הצטרפות' : 'Join';
  String get joinBadFormat => _he
      ? 'זה לא נראה כמו קוד. בדקו שיש 8 אותיות וספרות.'
      : 'This does not look like a code. Check the 8 letters and numbers.';
  String get joinBadCode => _he
      ? 'הקוד לא עובד. ייתכן שהוא שגוי, שבוטל או שעברו יותר מ-7 ימים. בקשו קוד חדש.'
      : 'This code does not work. It may be wrong, cancelled or older than 7 days. Ask for a new one.';
  String get joinBoardFull => _he ? 'הלוח הזה מלא.' : 'This board is full.';
  String get joinViewOnly => _he
      ? 'הלוח הזה כרגע לצפייה בלבד, אז אי אפשר להצטרף אליו.'
      : 'This board is view only right now, so nobody new can join.';
  String get joinTooMany => _he
      ? 'יותר מדי ניסיונות. חכו 10 דקות ונסו שוב.'
      : 'Too many tries. Wait 10 minutes and try again.';
}
