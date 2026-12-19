// Tests for the members screen: owner remove, leave confirm, errors, layout and access.
// Owns widget tests with DemoBoardDirectory plus RTL-1 and A11Y-1 checks in both languages.
// Run with: flutter test test/members_screen_test.dart

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:loudlines/design/tokens.dart';
import 'package:loudlines/l10n/strings.dart';
import 'package:loudlines/screens/members_screen.dart';
import 'package:loudlines/sync/board_directory.dart';
import 'package:loudlines/sync/demo_board_directory.dart';

/// Phone, small phone, Windows window and a pane-sized window.
const List<Size> sizes = <Size>[
  Size(412, 915),
  Size(320, 640),
  Size(1280, 800),
  Size(360, 420),
];

/// Pumps [build] in [language] at [size] and [textScale], and lets motion finish.
Future<void> pumpScreen(
  WidgetTester tester,
  Widget Function() build,
  AppLanguage language, {
  Size size = const Size(412, 915),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    WidgetsApp(
      color: Ink.black,
      builder: (context, _) => StringsScope(
        strings: language == AppLanguage.he ? Strings.he : Strings.en,
        child: Directionality(
          textDirection: language.direction,
          child: DefaultTextStyle(
            style: const TextStyle(color: Ink.black),
            child: build(),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// RTL-1 and A11Y-1 checks for one screen, in both languages.
void layoutAndA11y(String name, Widget Function() build) {
  for (final language in AppLanguage.values) {
    for (final size in sizes) {
      testWidgets(
        '$name ${language.name} ${size.width}x${size.height} lays out',
        (tester) async {
          await pumpScreen(tester, build, language, size: size);
          expect(tester.takeException(), isNull);
        },
      );
    }
    for (final scale in <double>[1.3, 2.0]) {
      testWidgets('$name ${language.name} text scale $scale lays out', (
        tester,
      ) async {
        await pumpScreen(tester, build, language, textScale: scale);
        expect(tester.takeException(), isNull);
        await pumpScreen(
          tester,
          build,
          language,
          size: const Size(320, 640),
          textScale: scale,
        );
        expect(tester.takeException(), isNull);
      });
    }
    testWidgets('$name ${language.name}: touch size, labels, contrast', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpScreen(tester, build, language);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });
  }
}

/// A board where I am a plain member and Omer owns it.
DemoBoardDirectory memberDirectory() => DemoBoardDirectory(
  members: <String, List<Member>>{
    'demo-board': <Member>[
      const Member(userId: 'friend', name: 'Omer', isOwner: true, isMe: false),
      const Member(userId: 'me', name: 'Ben', isOwner: false, isMe: true),
    ],
  },
);

void main() {
  var left = 0;
  Widget screen(DemoBoardDirectory dir) => MembersScreen(
    directory: dir,
    boardId: 'demo-board',
    boardName: 'Our board',
    onClose: () {},
    onLeft: () => left++,
  );

  setUp(() => left = 0);

  testWidgets('owner sees Remove on the friend only', (tester) async {
    await pumpScreen(
      tester,
      () => screen(DemoBoardDirectory()),
      AppLanguage.en,
    );
    expect(find.text('Ben'), findsOneWidget);
    expect(find.text('Omer'), findsOneWidget);
    expect(find.text('Remove'), findsOneWidget);
  });

  testWidgets('remove asks first, then removes the friend', (tester) async {
    final dir = DemoBoardDirectory();
    await pumpScreen(tester, () => screen(dir), AppLanguage.en);
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(dir.calls.any((c) => c.startsWith('removeMember')), isFalse);
    expect(find.textContaining('Remove Omer?'), findsOneWidget);
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(dir.calls, contains('removeMember demo-board friend'));
    expect(find.text('Omer'), findsNothing);
  });

  testWidgets('a plain member sees no Remove', (tester) async {
    await pumpScreen(tester, () => screen(memberDirectory()), AppLanguage.en);
    expect(find.text('Remove'), findsNothing);
  });

  testWidgets('owner leave text names the heir, then leaves', (tester) async {
    final dir = DemoBoardDirectory();
    await pumpScreen(tester, () => screen(dir), AppLanguage.en);
    await tester.tap(find.text('Leave this board'));
    await tester.pumpAndSettle();
    expect(find.text('The board passes to Omer.'), findsOneWidget);
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(dir.calls, contains('leave demo-board'));
    expect(left, 1);
  });

  testWidgets('member leave text', (tester) async {
    await pumpScreen(tester, () => screen(memberDirectory()), AppLanguage.he);
    await tester.tap(find.text('יציאה מהלוח'));
    await tester.pumpAndSettle();
    expect(find.text('כדי לחזור צריך קוד הזמנה שעדיין עובד.'), findsOneWidget);
  });

  testWidgets('cancel closes the confirm step', (tester) async {
    final dir = DemoBoardDirectory();
    await pumpScreen(tester, () => screen(dir), AppLanguage.en);
    await tester.tap(find.text('Leave this board'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Leave this board'), findsOneWidget);
    expect(left, 0);
  });

  testWidgets('not_owner refusal shows its text', (tester) async {
    final dir = DemoBoardDirectory();
    await pumpScreen(tester, () => screen(dir), AppLanguage.en);
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    dir.refuseWith = 'not_owner';
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Only the owner can remove people.'), findsOneWidget);
  });

  testWidgets('block asks first, then the person leaves my board', (
    tester,
  ) async {
    final dir = DemoBoardDirectory();
    await pumpScreen(tester, () => screen(dir), AppLanguage.en);
    await tester.tap(find.text('Block'));
    await tester.pumpAndSettle();
    expect(dir.blocked, isEmpty);
    expect(find.textContaining('Block Omer?'), findsOneWidget);
    await tester.tap(find.text('Block'));
    await tester.pumpAndSettle();
    expect(dir.blocked, <String>['friend']);
    expect(find.text('Omer is blocked.'), findsOneWidget);
    expect(find.text('Omer'), findsNothing);
  });

  testWidgets('a plain member can block and report too', (tester) async {
    await pumpScreen(tester, () => screen(memberDirectory()), AppLanguage.en);
    expect(find.text('Block'), findsOneWidget);
    expect(find.text('Report'), findsOneWidget);
    expect(find.text('Report this board'), findsOneWidget);
  });

  testWidgets('report a person sends board and person', (tester) async {
    final dir = DemoBoardDirectory();
    await pumpScreen(tester, () => screen(dir), AppLanguage.he);
    await tester.tap(find.text('דיווח'));
    await tester.pumpAndSettle();
    expect(find.textContaining('לדווח על Omer'), findsOneWidget);
    await tester.tap(find.text('לשלוח דיווח'));
    await tester.pumpAndSettle();
    expect(dir.reports, <(String, String?)>[('demo-board', 'friend')]);
    expect(find.text('הדיווח נשלח. תודה.'), findsOneWidget);
  });

  testWidgets('report the board sends no person', (tester) async {
    final dir = DemoBoardDirectory();
    await pumpScreen(tester, () => screen(dir), AppLanguage.en);
    await tester.tap(find.text('Report this board'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send report'));
    await tester.pumpAndSettle();
    expect(dir.reports, <(String, String?)>[('demo-board', null)]);
  });

  testWidgets('too many reports shows its text', (tester) async {
    final dir = DemoBoardDirectory();
    await pumpScreen(tester, () => screen(dir), AppLanguage.en);
    await tester.tap(find.text('Report this board'));
    await tester.pumpAndSettle();
    dir.refuseWith = 'too_many_reports';
    await tester.tap(find.text('Send report'));
    await tester.pumpAndSettle();
    expect(
      find.text('You sent many reports today. You can send more tomorrow.'),
      findsOneWidget,
    );
  });

  layoutAndA11y('members as owner', () => screen(DemoBoardDirectory()));
  layoutAndA11y('members member', () => screen(memberDirectory()));
}
