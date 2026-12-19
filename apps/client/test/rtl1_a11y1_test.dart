// RTL-1 and A11Y-1 for the Phase 2 screens (docs/PLAN.md section 7, evals).
// Owns the checks for direction, layout at several sizes and text scales, touch size,
// labels and contrast. Run with: flutter test test/rtl1_a11y1_test.dart

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:loudlines/app.dart';
import 'package:loudlines/design/tokens.dart';
import 'package:loudlines/l10n/strings.dart';

/// Phone, small phone, Windows window and a pane-sized window.
const List<Size> sizes = <Size>[
  Size(412, 915),
  Size(320, 640),
  Size(1280, 800),
  Size(360, 420),
];

const List<DemoStart> screens = <DemoStart>[
  DemoStart.boardEmpty,
  DemoStart.boardDrawing,
  DemoStart.invite,
  DemoStart.lineLab,
  DemoStart.boardList,
  DemoStart.join,
  DemoStart.members,
  DemoStart.history,
];

/// Pumps one screen at one size, language and text scale, and lets motion finish.
Future<void> pumpScreen(
  WidgetTester tester,
  DemoStart start,
  AppLanguage language, {
  Size size = const Size(412, 915),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(LoudLinesApp(start: start, language: language));
  await tester.pumpAndSettle();
}

/// WCAG contrast ratio between two colors.
double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  group('RTL-1', () {
    for (final language in AppLanguage.values) {
      for (final start in screens) {
        for (final size in sizes) {
          testWidgets(
            '${start.name} ${language.name} ${size.width}x${size.height} lays out',
            (tester) async {
              // A layout overflow throws in tests, so pumping is the check.
              await pumpScreen(tester, start, language, size: size);
              expect(tester.takeException(), isNull);
            },
          );
        }
      }
    }

    testWidgets('Hebrew board reads right to left', (tester) async {
      await pumpScreen(tester, DemoStart.boardEmpty, AppLanguage.he);
      final title = tester.getRect(find.text('הלוח שלנו'));
      final red = tester.getCenter(find.bySemanticsLabel('עט אדום'));
      final undo = tester.getCenter(find.bySemanticsLabel('ביטול הקו האחרון'));
      expect(
        title.right,
        greaterThan(412 - 60),
        reason: 'title starts at the right',
      );
      expect(red.dx, greaterThan(undo.dx), reason: 'first pen is at the right');
    });

    testWidgets('English board reads left to right', (tester) async {
      await pumpScreen(tester, DemoStart.boardEmpty, AppLanguage.en);
      final title = tester.getRect(find.text('Our board'));
      final red = tester.getCenter(find.bySemanticsLabel('Red pen'));
      final undo = tester.getCenter(find.bySemanticsLabel('Undo last line'));
      expect(title.left, lessThan(60));
      expect(red.dx, lessThan(undo.dx));
    });

    testWidgets('invite code stays left to right inside Hebrew', (
      tester,
    ) async {
      await pumpScreen(tester, DemoStart.invite, AppLanguage.he);
      final code = tester.widget<Text>(find.text('K7Q4 M2HX'));
      expect(code.textDirection, TextDirection.ltr);
      final label = tester.getRect(find.text('קוד הזמנה'));
      final codeRect = tester.getRect(find.text('K7Q4 M2HX'));
      expect(
        (codeRect.right - label.right).abs(),
        lessThan(4),
        reason: 'code starts at the right edge, like the Hebrew label',
      );
    });
  });

  group('A11Y-1', () {
    for (final language in AppLanguage.values) {
      for (final start in screens) {
        testWidgets('${start.name} ${language.name}: touch size and labels', (
          tester,
        ) async {
          final handle = tester.ensureSemantics();
          await pumpScreen(tester, start, language);
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          handle.dispose();
        });

        for (final scale in <double>[1.3, 2.0]) {
          testWidgets(
            '${start.name} ${language.name}: text scale $scale lays out',
            (tester) async {
              await pumpScreen(tester, start, language, textScale: scale);
              expect(tester.takeException(), isNull);
              await pumpScreen(
                tester,
                start,
                language,
                size: const Size(320, 640),
                textScale: scale,
              );
              expect(tester.takeException(), isNull);
            },
          );
        }
      }
    }

    test('text color pairs meet WCAG AA', () {
      // Normal text needs 4.5:1. Black on red is used only for sign text of 68 px
      // and more (large text, 3:1); small text on the invite page sits on paper.
      expect(contrast(Ink.black, Ink.paper), greaterThanOrEqualTo(4.5));
      expect(contrast(Ink.paper, Ink.black), greaterThanOrEqualTo(4.5));
      expect(contrast(Ink.white, Ink.blue), greaterThanOrEqualTo(4.5));
      expect(contrast(Ink.black, Ink.red), greaterThanOrEqualTo(3));
    });

    test('line colors stand out from the paper (3:1 for graphics)', () {
      for (final color in Ink.lineColors) {
        expect(
          contrast(color, Ink.paper),
          greaterThanOrEqualTo(3),
          reason: '$color',
        );
      }
    });
  });
}
