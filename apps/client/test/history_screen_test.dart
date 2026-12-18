// Tests for the history screen: rows, formatted times, tap, empty text, layout and access.
// Owns widget tests with DemoBoardDirectory plus RTL-1 and A11Y-1 checks in both languages.
// Run with: flutter test test/history_screen_test.dart

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:loudlines/design/tokens.dart';
import 'package:loudlines/l10n/strings.dart';
import 'package:loudlines/screens/history_screen.dart';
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

DemoBoardDirectory twoPages() => DemoBoardDirectory(
  history: <String, List<HistoryPage>>{
    'demo-board': <HistoryPage>[
      HistoryPage(
        id: 'p3',
        number: 3,
        clearedAt: DateTime(2026, 12, 17, 21, 30),
      ),
      HistoryPage(id: 'p2', number: 2, clearedAt: DateTime(2026, 1, 5, 9, 5)),
    ],
  },
);

DemoBoardDirectory noPages() =>
    DemoBoardDirectory(history: <String, List<HistoryPage>>{});

void main() {
  HistoryPage? opened;
  Widget screen(DemoBoardDirectory dir) => HistoryScreen(
    directory: dir,
    boardId: 'demo-board',
    onOpenPage: (page) => opened = page,
    onClose: () {},
  );

  setUp(() => opened = null);

  testWidgets('english rows', (tester) async {
    await pumpScreen(tester, () => screen(twoPages()), AppLanguage.en);
    expect(find.text('Page 3'), findsOneWidget);
    expect(find.text('cleared 17 Dec, 21:30'), findsOneWidget);
    expect(find.text('cleared 5 Jan, 09:05'), findsOneWidget);
  });

  testWidgets('hebrew rows', (tester) async {
    await pumpScreen(tester, () => screen(twoPages()), AppLanguage.he);
    expect(find.text('דף 3'), findsOneWidget);
    expect(find.text('נוקה ב\u05BE17 בדצמבר, 21:30'), findsOneWidget);
    expect(find.text('נוקה ב\u05BE5 בינואר, 09:05'), findsOneWidget);
  });

  testWidgets('tap opens the page', (tester) async {
    await pumpScreen(tester, () => screen(twoPages()), AppLanguage.en);
    await tester.tap(find.text('Page 2'));
    await tester.pumpAndSettle();
    expect(opened?.id, 'p2');
  });

  testWidgets('empty text', (tester) async {
    await pumpScreen(tester, () => screen(noPages()), AppLanguage.en);
    expect(
      find.text(
        'No earlier pages yet. When the board is cleared, the old page waits here.',
      ),
      findsOneWidget,
    );
  });

  layoutAndA11y('history', () => screen(twoPages()));
  layoutAndA11y('history empty', () => screen(noPages()));
}
