// Phase 4 step 10 wiring checks: the board page with its new menu, text and photo on the board, the
// greyed undo, view-only and read-only boards, and the app moving between board list, people and
// history in the demo (pretend boards, no network). Run with: flutter test test/board_screens_test.dart

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:loudlines/app.dart';
import 'package:loudlines/board/board_extra.dart';
import 'package:loudlines/board/board_model.dart';
import 'package:loudlines/board/board_view.dart';
import 'package:loudlines/l10n/strings.dart';
import 'package:loudlines/screens/board_list_screen.dart';
import 'package:loudlines/screens/page_view_screen.dart';
import 'package:loudlines/sync/board_op.dart';
import 'package:loudlines/sync/demo_board_directory.dart';
import 'package:loudlines/sync/page_state.dart';

/// A 1x1 PNG photo.
final List<int> _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

/// Pumps the demo app at phone size in English.
Future<void> _pumpApp(
  WidgetTester tester, {
  DemoStart start = DemoStart.boardEmpty,
  DemoBoardDirectory? directory,
}) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    LoudLinesApp(
      start: start,
      language: AppLanguage.en,
      demoDirectory: directory,
    ),
  );
  await tester.pumpAndSettle();
}

/// Opens the board menu and taps [item].
Future<void> _menu(WidgetTester tester, String item) async {
  await tester.tap(find.bySemanticsLabel('More'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(item));
  await tester.pumpAndSettle();
}

/// The board model behind the board page.
BoardModel _model(WidgetTester tester) =>
    tester.widget<BoardView>(find.byType(BoardView)).model;

void main() {
  testWidgets('the board fills the page width', (tester) async {
    await _pumpApp(tester);
    expect(tester.getRect(find.byType(BoardView)).width, 412);
  });

  testWidgets('undo is greyed out until there is something to take back', (
    tester,
  ) async {
    await _pumpApp(tester);
    final handle = tester.ensureSemantics();
    Matcher undoIs({required bool enabled}) =>
        isSemantics(hasEnabledState: true, isEnabled: enabled);
    Object undo() =>
        tester.getSemantics(find.bySemanticsLabel('Undo last line').first);
    expect(undo(), undoIs(enabled: false));
    final board = tester.getRect(find.byType(BoardView));
    await tester.dragFrom(board.center, const Offset(60, 40));
    await tester.pumpAndSettle();
    expect(undo(), undoIs(enabled: true));
    handle.dispose();
  });

  testWidgets('the menu has the new items and adds a text to the board', (
    tester,
  ) async {
    await _pumpApp(tester);
    await tester.tap(find.bySemanticsLabel('More'));
    await tester.pumpAndSettle();
    for (final item in <String>[
      'My boards',
      'Invite to the board',
      'People on the board',
      'Add text',
      'Add a photo',
      'Earlier pages',
    ]) {
      expect(find.text(item), findsOneWidget, reason: item);
    }
    await tester.tap(find.text('Add text'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'Hello there');
    await tester.tap(find.text('Put on the board').last);
    await tester.pumpAndSettle();
    final model = _model(tester);
    expect(model.extras.single.text, 'Hello there');
    expect(find.text('Put on the board'), findsNothing, reason: 'panel closed');
  });

  test('a text is erased whole by either eraser, and undo brings it back', () {
    final model = BoardModel(withFakeFriend: false);
    expect(model.addText('Hi', 0.1), isTrue);
    final box = model.extras.single.box;
    model
      ..pickEraser(Tool.erasePart)
      ..down(box.center.dx, box.center.dy)
      ..up();
    expect(model.extras, isEmpty);
    model.undo();
    expect(model.extras, hasLength(1));
    model
      ..pickEraser(Tool.eraseLine)
      ..down(box.left - 0.2, box.center.dy)
      ..move(box.right + 0.2, box.center.dy)
      ..up();
    expect(model.extras, isEmpty, reason: 'a fast sweep across still hits it');
  });

  testWidgets('a photo is placed on the demo board with its shape kept', (
    tester,
  ) async {
    final model = BoardModel(withFakeFriend: false);
    final result = await tester.runAsync(
      () => model.addPhoto(Uint8List.fromList(_png), 400, 200),
    );
    expect(result, PhotoResult.done);
    final photo = model.extras.single;
    expect(photo.kind, ExtraKind.photo);
    expect(photo.w / photo.h, closeTo(2, 0.001));
    expect(photo.x + photo.w, lessThanOrEqualTo(1));
    expect(model.photoImages[photo.path], isNotNull);
  });

  test('a view-only board takes no lines, texts, photos or undo', () async {
    final model = BoardModel(withFakeFriend: false)..viewOnly = true;
    model
      ..down(0.1, 0.1)
      ..move(0.3, 0.3)
      ..up();
    expect(model.finished, isEmpty);
    expect(model.addText('no', 0.05), isFalse);
    expect(
      await model.addPhoto(Uint8List.fromList(_png), 1, 1),
      PhotoResult.refused,
    );
    expect(model.canUndo, isFalse);
  });

  testWidgets('a view-only board says so and hides the adding items', (
    tester,
  ) async {
    await _pumpApp(tester);
    _model(tester).viewOnly = true;
    await tester.pumpAndSettle();
    expect(find.textContaining('View only'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('More'));
    await tester.pumpAndSettle();
    expect(find.text('Add text'), findsNothing);
    expect(find.text('Add a photo'), findsNothing);
    expect(find.text('Invite to the board'), findsNothing);
    expect(find.text('Earlier pages'), findsOneWidget);
  });

  test('a page from history shows its items and draws nothing', () {
    final items = PageState.visible(<BoardOp>[
      BoardOp.stroke(
        id: 's1',
        pageId: 'p',
        authorId: 'a',
        style: 'brush',
        color: 0xFF000000,
        points: const <OpPoint>[OpPoint(0.1, 0.1, 0), OpPoint(0.5, 0.5, 8)],
      ).confirmed(1),
      BoardOp.text(
        id: 't1',
        pageId: 'p',
        authorId: 'a',
        text: 'old',
        x: 0.1,
        y: 0.8,
        size: 0.05,
        color: 0xFF000000,
      ).confirmed(2),
    ]);
    final model = BoardModel.page(items);
    expect(model.finished, hasLength(1));
    expect(model.extras.single.text, 'old');
    expect(model.canDraw, isFalse);
    model
      ..down(0.2, 0.2)
      ..move(0.4, 0.4)
      ..up();
    expect(model.finished, hasLength(1));
  });

  test('picking a line style reports its key for saving', () {
    final saved = <String>[];
    final model = BoardModel(withFakeFriend: false)..onStyleChanged = saved.add;
    model
      ..nextStyle()
      ..nextStyle();
    expect(saved, <String>['fineLiner', 'marker']);
    model.setStyleKey('brush');
    expect(saved, hasLength(2), reason: 'loading a style does not save it');
  });

  testWidgets('My boards opens the list, and picking a board goes back', (
    tester,
  ) async {
    await _pumpApp(tester);
    await _menu(tester, 'My boards');
    expect(find.byType(BoardListScreen), findsOneWidget);
    await tester.tap(find.textContaining('Our board').first);
    await tester.pumpAndSettle();
    expect(find.byType(BoardListScreen), findsNothing);
  });

  testWidgets('leaving the board makes the board list the home page', (
    tester,
  ) async {
    final directory = DemoBoardDirectory();
    await _pumpApp(tester, directory: directory);
    await _menu(tester, 'People on the board');
    await tester.tap(find.text('Leave this board'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave').last);
    await tester.pumpAndSettle();
    expect(directory.calls, contains('leave demo-board'));
    expect(find.byType(BoardListScreen), findsOneWidget);
    expect(find.byType(BoardView), findsNothing);
    expect(find.text('No boards yet'), findsOneWidget);
  });

  testWidgets('an earlier page opens read-only from the history list', (
    tester,
  ) async {
    await _pumpApp(tester);
    await _menu(tester, 'Earlier pages');
    await tester.tap(find.text('Page 1'));
    await tester.pumpAndSettle();
    expect(find.byType(PageViewScreen), findsOneWidget);
    expect(find.text('This page was empty'), findsOneWidget);
  });
}
