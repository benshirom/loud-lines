// Board behavior checks for Phase 2: board shape, input bounds, erase and undo,
// reduced motion and the friend's arriving tag. Fake data only, no network.
// Run with: flutter test test/board_test.dart

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:loudlines/app.dart';
import 'package:loudlines/board/board_model.dart';
import 'package:loudlines/board/board_view.dart';
import 'package:loudlines/design/icons.dart';
import 'package:loudlines/l10n/strings.dart';

/// Sets the window size and text scale for one test.
void setView(WidgetTester tester, Size size, {double textScale = 1}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

void main() {
  test('every demo point is on the board', () {
    final lines = <dynamic>[...fakeFriendLines(), fakeMyLine()];
    for (final line in lines) {
      for (final p in line.points) {
        expect(p.x, inInclusiveRange(0, 1));
        expect(p.y, inInclusiveRange(0, boardHeight));
      }
    }
  });

  test('undo after an erase brings the erased line back', () {
    final model = BoardModel(withFakeFriend: false);
    model
      ..down(0.1, 0.1)
      ..move(0.3, 0.1)
      ..up()
      ..down(0.1, 0.5)
      ..move(0.3, 0.5)
      ..up();
    model
      ..pickEraser()
      ..down(0.2, 0.1)
      ..up();
    expect(model.finished.length, 1);
    model.undo();
    expect(model.finished.length, 2);
  });

  test('the eraser hits a sparse, fast line between its points', () {
    final model = BoardModel(withFakeFriend: false);
    model
      ..down(0.1, 0.5)
      ..move(0.9, 0.5)
      ..up();
    model
      ..pickEraser()
      ..down(0.5, 0.3)
      ..move(0.5, 0.7)
      ..up();
    expect(model.finished, isEmpty);
  });

  testWidgets('a touch outside the board does not start a line', (
    tester,
  ) async {
    setView(tester, const Size(412, 915));
    await tester.pumpWidget(
      const LoudLinesApp(start: DemoStart.boardEmpty, language: AppLanguage.en),
    );
    final view = tester.getRect(find.byType(BoardView));
    final frame = BoardFrame.fit(view.size);
    expect(frame.rect.bottom, lessThan(view.height - 10));
    final outside = view.topLeft + Offset(view.width / 2, view.height - 5);
    await tester.dragFrom(outside, const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(find.text('Just\ndraw'), findsOneWidget, reason: 'still empty');
  });

  for (final language in AppLanguage.values) {
    for (final scale in <double>[1, 2]) {
      for (final size in <Size>[const Size(412, 915), const Size(170, 600)]) {
        testWidgets(
          'arriving tag fits: ${language.name} x$scale ${size.width}',
          (tester) async {
            setView(tester, size, textScale: scale);
            await tester.pumpWidget(
              LoudLinesApp(start: DemoStart.boardDrawing, language: language),
            );
            await tester.pump(const Duration(milliseconds: 400));
            await tester.pump(const Duration(milliseconds: 400));
            final strings = language == AppLanguage.he
                ? Strings.he
                : Strings.en;
            final tag = find.text(strings.isDrawing(strings.friendName));
            expect(tag, findsOneWidget, reason: 'tag shows mid play-in');
            final rect = tester.getRect(tag);
            expect(rect.left, greaterThanOrEqualTo(-0.5));
            expect(rect.right, lessThanOrEqualTo(size.width + 0.5));
            expect(tester.takeException(), isNull);
            await tester.pumpAndSettle();
          },
        );
      }
    }
  }

  testWidgets('reduced motion: friend lines land at once', (tester) async {
    setView(tester, const Size(412, 915));
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(
      const LoudLinesApp(
        start: DemoStart.boardDrawing,
        language: AppLanguage.en,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    final board = tester.state(find.byType(LoudLinesApp));
    expect(board, isNotNull);
    // No line is half drawn: the friend's two lines and mine are all finished.
    final model = (tester.widget(find.byType(BoardView)) as BoardView).model;
    expect(model.arriving, isNull);
    expect(model.finished.length, 3);
    await tester.pumpAndSettle();
  });

  testWidgets('undo icon points backwards in Hebrew only', (tester) async {
    Future<bool> flipped(AppLanguage language) async {
      // A new key per language: the app reads its language once, when created.
      await tester.pumpWidget(
        LoudLinesApp(
          key: ValueKey<AppLanguage>(language),
          start: DemoStart.boardEmpty,
          language: language,
        ),
      );
      final icon = find.byWidgetPredicate(
        (w) => w is SignIconView && w.icon == SignIcon.undo,
      );
      return find
          .descendant(of: icon, matching: find.byType(Transform))
          .evaluate()
          .isNotEmpty;
    }

    setView(tester, const Size(412, 915));
    expect(await flipped(AppLanguage.he), isTrue);
    expect(await flipped(AppLanguage.en), isFalse);
  });

  testWidgets('a tap beside the open menu closes it and draws nothing', (
    tester,
  ) async {
    setView(tester, const Size(412, 915));
    await tester.pumpWidget(
      const LoudLinesApp(start: DemoStart.boardEmpty, language: AppLanguage.en),
    );
    await tester.tap(find.bySemanticsLabel('More'));
    await tester.pumpAndSettle();
    expect(find.text('Line lab'), findsOneWidget);
    final view = tester.getRect(find.byType(BoardView));
    await tester.tapAt(view.center + const Offset(-120, 100));
    await tester.pumpAndSettle();
    expect(find.text('Line lab'), findsNothing);
    expect(find.text('Just\ndraw'), findsOneWidget, reason: 'nothing drawn');
  });
}
