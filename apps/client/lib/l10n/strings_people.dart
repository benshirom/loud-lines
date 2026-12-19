// The texts of the invite, members and history screens, and the words for their server errors.
// Owns wording only, as an extension on Strings (Hebrew plain and gender-neutral).
// Used by invite_screen.dart, members_screen.dart and history_screen.dart.

import '../sync/board_directory.dart';
import '../sync/sync_engine.dart';
import 'strings.dart';

extension PeopleStrings on Strings {
  bool get _he => language == AppLanguage.he;

  // Errors shared by the three screens.
  String get peopleOffline => _he
      ? 'צריך חיבור לרשת כדי להמשיך.'
      : 'This needs a connection. Check your network.';
  String get peopleGeneric =>
      _he ? 'משהו השתבש. נסו שוב.' : 'Something went wrong. Try again.';
  String get peopleNotMember =>
      _he ? 'אתם כבר לא על הלוח הזה.' : 'You are not on this board any more.';
  String get peopleViewOnly => _he
      ? 'הלוח הזה לצפייה בלבד, אז אי אפשר להזמין אליו.'
      : 'This board is view only, so no new invites.';
  String get peopleTooManyInvites => _he
      ? 'יש 20 הזמנות פתוחות ללוח הזה. חכו שחלק מהן יפוגו.'
      : 'This board has 20 open invites. Wait for some to run out.';
  String get peopleNotOwner => _he
      ? 'רק הבעלים יכולים להסיר אנשים.'
      : 'Only the owner can remove people.';

  /// The plain words for a failed call: no connection, a known refusal, or something else.
  String peopleErrorText(Object error) {
    if (error is OfflineException) return peopleOffline;
    if (error is BoardRefused) {
      return switch (error.code) {
        'board_view_only' => peopleViewOnly,
        'too_many_invites' => peopleTooManyInvites,
        'not_owner' => peopleNotOwner,
        'not_member' || 'not_allowed' => peopleNotMember,
        'too_many_reports' => peopleTooManyReports,
        'account_blocked' => peopleAccountBlocked,
        _ => peopleGeneric,
      };
    }
    return peopleGeneric;
  }

  /// True when trying the same call again can help.
  bool peopleCanRetry(Object error) => error is! BoardRefused;

  // Invite screen.
  String get inviteMaking => _he ? 'מכינים קוד...' : 'Making a code...';
  String get inviteNewCode => _he ? 'קוד חדש' : 'New code';
  String get inviteCopied =>
      _he ? 'הועתק. אפשר להדביק בהודעה.' : 'Copied. Paste it in a message.';
  String get inviteSubject => 'Loud Lines';

  /// How long the code works, in whole days (at least one).
  String inviteWorksDays(int days) {
    if (_he) {
      return days == 1 ? 'הקוד עובד יום אחד' : 'הקוד עובד $days ימים';
    }
    return days == 1 ? 'Works for 1 day' : 'Works for $days days';
  }

  /// The message that goes out with the invite.
  String inviteMessage(String code, String link) => _he
      ? 'בואו לצייר איתי ב-Loud Lines. קוד: $code  קישור: $link'
      : 'Come draw with me on Loud Lines. Code: $code  Link: $link';

  // Members screen.
  String get membersTitle => _he ? 'מי על הלוח' : 'People on the board';
  String get membersLoading => _he ? 'טוענים...' : 'Loading...';
  String get membersWorking => _he ? 'רגע...' : 'One moment...';
  String get someone => _he ? 'מישהו' : 'Someone';
  String get tagOwner => _he ? 'בעלים' : 'owner';
  String get tagMe => _he ? 'אני' : 'you';
  String get removeMember => _he ? 'הסרה' : 'Remove';
  String get cancel => _he ? 'ביטול' : 'Cancel';
  String get leaveBoard => _he ? 'יציאה מהלוח' : 'Leave this board';
  String get leave => _he ? 'יציאה' : 'Leave';

  /// The question before removing a person.
  String removeQuestion(String name) => _he
      ? 'להסיר את $name? הקווים שלהם נשארים על הלוח. קודי הזמנה פתוחים יפסיקו לעבוד.'
      : 'Remove $name? Their lines stay on the board. Open invite codes stop working.';

  // Block and report (Phase 6, decision 0016).
  String get blockPerson => _he ? 'חסימה' : 'Block';
  String get reportPerson => _he ? 'דיווח' : 'Report';
  String get reportBoard => _he ? 'דיווח על הלוח' : 'Report this board';
  String get reportSend => _he ? 'לשלוח דיווח' : 'Send report';

  /// The question before blocking a person.
  String blockQuestion(String name) => _he
      ? 'לחסום את $name? הם יוצאים מהלוחות שלכם ולא יוכלו להצטרף אליהם שוב. בלוח של מישהו אחר אפשר לצאת או לדווח.'
      : 'Block $name? They leave the boards you own and cannot join them again. On someone else\'s board you can leave or report.';

  /// The question before reporting a person on this board.
  String reportPersonQuestion(String name) => _he
      ? 'לדווח על $name לצוות של Loud Lines? הצוות יוכל לפתוח את הלוח הזה כדי לבדוק.'
      : 'Report $name to the Loud Lines team? The team can then open this board to check.';
  String get reportBoardQuestion => _he
      ? 'לדווח על הלוח לצוות של Loud Lines? הצוות יוכל לפתוח את הציורים שלו כדי לבדוק.'
      : 'Report this board to the Loud Lines team? The team can then open its drawings to check.';
  String get reportSent =>
      _he ? 'הדיווח נשלח. תודה.' : 'Report sent. Thank you.';
  String blockedDone(String name) =>
      _he ? '$name חסומים.' : '$name is blocked.';
  String get peopleTooManyReports => _he
      ? 'שלחתם הרבה דיווחים היום. אפשר לשלוח שוב מחר.'
      : 'You sent many reports today. You can send more tomorrow.';
  String get peopleAccountBlocked => _he
      ? 'החשבון הזה חסום. אפשר לפנות לתמיכה מדף החשבון.'
      : 'This account is blocked. You can contact support from the account page.';

  /// What happens when the owner leaves and others stay.
  String leaveOwnerHeir(String name) =>
      _he ? 'הלוח עובר אל $name.' : 'The board passes to $name.';
  String get leaveAlone => _he
      ? 'אתם היחידים כאן, אז הלוח והציורים שלו יימחקו.'
      : 'You are the only one here, so the board and its drawings will be deleted.';
  String get leaveMember => _he
      ? 'כדי לחזור צריך קוד הזמנה שעדיין עובד.'
      : 'To come back, you need an invite code that still works.';

  // History screen.
  String get historyTitle => _he ? 'דפים קודמים' : 'Earlier pages';
  String get historyHelp => _he
      ? 'כל ניקוי שומר כאן את הדף הישן. אפשר להסתכל בדפים האלה, אי אפשר לשנות אותם.'
      : 'Every clear keeps the old page here. Pages here can be looked at, not changed.';
  String get historyEmpty => _he
      ? 'עוד אין דפים קודמים. כשינקו את הלוח, הדף הישן יחכה כאן.'
      : 'No earlier pages yet. When the board is cleared, the old page waits here.';
  String historyPage(int number) => _he ? 'דף $number' : 'Page $number';

  /// "cleared 17 Dec, 21:30" in the person's language; [time] is shown as given (local).
  String historyCleared(DateTime time) {
    final months = _he ? _monthsHe : _monthsEn;
    final hh = time.hour.toString().padLeft(2, '0');
    final mm = time.minute.toString().padLeft(2, '0');
    final day = '${time.day} ${months[time.month - 1]}, $hh:$mm';
    return _he ? 'נוקה ב־$day' : 'cleared $day';
  }
}

const List<String> _monthsEn = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

const List<String> _monthsHe = <String>[
  'בינואר',
  'בפברואר',
  'במרץ',
  'באפריל',
  'במאי',
  'ביוני',
  'ביולי',
  'באוגוסט',
  'בספטמבר',
  'באוקטובר',
  'בנובמבר',
  'בדצמבר',
];
