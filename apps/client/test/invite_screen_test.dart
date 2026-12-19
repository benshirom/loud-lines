// Tests for the invite screen: code, send, new code, refusals, offline, layout and access.
// Owns widget tests with DemoBoardDirectory plus RTL-1 and A11Y-1 checks in both languages.
// Run with: flutter test test/invite_screen_test.dart

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:loudlines/design/tokens.dart';
import 'package:loudlines/l10n/strings.dart';
import 'package:loudlines/platform/share_text.dart';
import 'package:loudlines/screens/invite_screen.dart';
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

void main() {
  Widget screen(DemoBoardDirectory dir, {ShareText? share}) => InviteScreen(
    onClose: () {},
    directory: dir,
    boardId: 'demo-board',
    share: share ?? (text, {subject}) async => true,
  );

  testWidgets('shows the grouped code, ltr, at the start edge', (tester) async {
    final dir = DemoBoardDirectory();
    await pumpScreen(tester, () => screen(dir), AppLanguage.he);
    final code = tester.widget<Text>(find.text('K7Q4 M2HX'));
    expect(code.textDirection, TextDirection.ltr);
    final label = tester.getRect(find.text('קוד הזמנה'));
    final codeRect = tester.getRect(find.text('K7Q4 M2HX'));
    expect((codeRect.right - label.right).abs(), lessThan(4));
    expect(find.text('הקוד עובד 7 ימים'), findsOneWidget);
    expect(find.text('loudlines://join/K7Q4M2HX'), findsOneWidget);
  });

  testWidgets('english expiry text', (tester) async {
    await pumpScreen(
      tester,
      () => screen(DemoBoardDirectory()),
      AppLanguage.en,
    );
    expect(find.text('Works for 7 days'), findsOneWidget);
  });

  testWidgets('send passes the code and link to share', (tester) async {
    String? sent;
    final dir = DemoBoardDirectory();
    await pumpScreen(
      tester,
      () => screen(
        dir,
        share: (text, {subject}) async {
          sent = text;
          return true;
        },
      ),
      AppLanguage.en,
    );
    await tester.tap(find.text('Send a link'));
    await tester.pumpAndSettle();
    expect(sent, contains('K7Q4M2HX'));
    expect(sent, contains('loudlines://join/K7Q4M2HX'));
    expect(find.text('Copied. Paste it in a message.'), findsNothing);
  });

  testWidgets('a copy result shows the copied tag', (tester) async {
    final dir = DemoBoardDirectory();
    await pumpScreen(
      tester,
      () => screen(dir, share: (text, {subject}) async => false),
      AppLanguage.he,
    );
    await tester.tap(find.text('שלחו קישור'));
    await tester.pumpAndSettle();
    expect(find.text('הועתק. אפשר להדביק בהודעה.'), findsOneWidget);
  });

  testWidgets('New code revokes the shown code and makes a new one', (
    tester,
  ) async {
    final dir = DemoBoardDirectory();
    await pumpScreen(tester, () => screen(dir), AppLanguage.en);
    await tester.tap(find.text('New code'));
    await tester.pumpAndSettle();
    expect(dir.calls.where((c) => c.startsWith('createInvite')).length, 1);
    expect(dir.calls, contains('replaceInvite demo-board K7Q4M2HX'));
  });

  testWidgets('view only refusal shows its text', (tester) async {
    final dir = DemoBoardDirectory()..refuseWith = 'board_view_only';
    await pumpScreen(tester, () => screen(dir), AppLanguage.en);
    expect(
      find.text('This board is view only, so no new invites.'),
      findsOneWidget,
    );
    expect(find.text('Send a link'), findsNothing);
  });

  testWidgets('offline then retry shows the code', (tester) async {
    final dir = DemoBoardDirectory()..offline = true;
    await pumpScreen(tester, () => screen(dir), AppLanguage.en);
    expect(find.textContaining('needs a connection'), findsOneWidget);
    dir.offline = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('K7Q4 M2HX'), findsOneWidget);
  });

  layoutAndA11y('invite', () => screen(DemoBoardDirectory()));
  layoutAndA11y(
    'invite error',
    () => screen(DemoBoardDirectory()..refuseWith = 'too_many_invites'),
  );
}
