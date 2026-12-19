// Board behavior checks for Phase 2: board shape, input bounds, erase and undo,
// reduced motion and the friend's arriving tag. Fake data only, no network.
// Run with: flutter test test/board_test.dart

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:loudlines/app.dart';
import 'package:loudlines/board/board_model.dart';
import 'package:loudlines/board/board_view.dart';
import 'package:loudlines/design/icons.dart';
import 'package:loudlines/l10n/strings.dart';
import 'package:loudlines/line/ink_stroke.dart';
import 'package:loudlines/line/line_style.dart';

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

  test(
    'the line style is picked apart from the color, and old lines keep theirs',
    () {
      final model = BoardModel(withFakeFriend: false);
      model
        ..down(0.1, 0.1)
        ..move(0.3, 0.2)
        ..up();
      model
        ..nextStyle()
        ..pickPen(BoardModel.penColors[1])
        ..down(0.2, 0.3)
        ..move(0.4, 0.4)
        ..up();
      final lines = model.finished;
      expect(lines[0].style.name, LineStyles.brush.name);
      expect(lines[1].style.name, LineStyles.fineLiner.name);
      expect(
        lines[1].style.color,
        BoardModel.penColors[1],
        reason: 'the pen still sets the color',
      );
      model
        ..nextStyle()
        ..nextStyle();
      expect(
        model.myStyle.name,
        LineStyles.brush.name,
        reason: 'three taps go round',
      );
    },
  );

  testWidgets('the style switch in the tool bar changes my line style', (
    tester,
  ) async {
    setView(tester, const Size(412, 915));
    await tester.pumpWidget(
      const LoudLinesApp(start: DemoStart.boardEmpty, language: AppLanguage.he),
    );
    await tester.pumpAndSettle();
    expect(find.text(Strings.he.styleBrush), findsOneWidget);
    await tester.tap(find.text(Strings.he.styleBrush));
    await tester.pumpAndSettle();
    expect(find.text(Strings.he.styleFineLiner), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        Strings.he.lineStyleLabel(Strings.he.styleFineLiner),
      ),
      findsOneWidget,
    );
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
      ..pickEraser(Tool.eraseLine)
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
      ..pickEraser(Tool.eraseLine)
      ..down(0.5, 0.3)
      ..move(0.5, 0.7)
      ..up();
    expect(model.finished, isEmpty);
  });

  test('part eraser cuts a line in two; one undo brings it back whole', () {
    final model = BoardModel(withFakeFriend: false);
    model.down(0.1, 0.5);
    for (var i = 1; i <= 80; i++) {
      model.move(0.1 + 0.8 * i / 80, 0.5);
    }
    model.up();
    final before = model.finished.single.points.length;
    model
      ..pickEraser(Tool.erasePart)
      ..down(0.5, 0.45)
      ..move(0.5, 0.5)
      ..move(0.5, 0.55)
      ..up();
    expect(model.finished.length, 2, reason: 'a left and a right piece');
    final kept = model.finished.fold<int>(0, (n, s) => n + s.points.length);
    expect(kept, lessThan(before));
    model.undo();
    expect(model.finished.single.points.length, before);
  });

  test('whole-line eraser: one gesture over two lines is one undo step', () {
    final model = BoardModel(withFakeFriend: false);
    for (final y in <double>[0.3, 0.6]) {
      model
        ..down(0.1, y)
        ..move(0.9, y)
        ..up();
    }
    model
      ..pickEraser(Tool.eraseLine)
      ..down(0.5, 0.2)
      ..move(0.5, 0.7)
      ..up();
    expect(model.finished, isEmpty);
    model.undo();
    expect(model.finished.length, 2);
  });

  test('a light pen press draws a thinner line than a hard press', () {
    double width(double pressure) {
      final line = InkStroke(style: LineStyles.brush, author: 'me');
      for (var i = 0; i <= 40; i++) {
        line.add(InkPoint(0.1 + 0.8 * i / 40, 0.5, i * 8, pressure));
      }
      return line.fullPath(const Size(400, 400)).getBounds().height;
    }

    expect(width(0.1), lessThan(width(0.9) * 0.6));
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

  testWidgets('a mouse line gets the thin pen width, a finger line does not', (
    tester,
  ) async {
    setView(tester, const Size(412, 915));
    await tester.pumpWidget(
      const LoudLinesApp(start: DemoStart.boardEmpty, language: AppLanguage.en),
    );
    final model = (tester.widget(find.byType(BoardView)) as BoardView).model;
    final center = tester.getCenter(find.byType(BoardView));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.down(center);
    await mouse.moveBy(const Offset(60, 0));
    await mouse.moveBy(const Offset(60, 10));
    await mouse.up();
    await tester.pump();
    final mouseLine = model.finished.last;
    expect(mouseLine.hasPressure, isTrue);
    expect(mouseLine.points.every((p) => p.pressure == mousePressure), isTrue);
    await tester.dragFrom(center + const Offset(0, 80), const Offset(100, 0));
    await tester.pump();
    expect(
      model.finished.last.hasPressure,
      isFalse,
      reason: 'finger: width from speed',
    );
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
