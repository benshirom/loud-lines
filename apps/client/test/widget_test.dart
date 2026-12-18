// Smoke test for the app shell.
// Checks that the app starts on the board and that the fake friend's lines play in.

import 'package:flutter_test/flutter_test.dart';

import 'package:loudlines/app.dart';
import 'package:loudlines/board/board_model.dart';
import 'package:loudlines/l10n/strings.dart';

void main() {
  testWidgets('app starts on the empty board', (tester) async {
    await tester.pumpWidget(
      const LoudLinesApp(start: DemoStart.boardEmpty, language: AppLanguage.en),
    );
    expect(find.text('Our board'), findsOneWidget);
    expect(find.text('Just\ndraw'), findsOneWidget);
  });

  test('friend lines play in, then land on the board', () {
    final model = BoardModel(withFakeFriend: true);
    expect(model.tickFriend(16), isTrue);
    expect(model.friendIsDrawing, isTrue);
    for (var i = 0; i < 400; i++) {
      model.tickFriend(16);
    }
    expect(model.friendIsDrawing, isFalse);
    expect(model.finished.length, 2);
  });

  test('reduced motion lands every friend line at once', () {
    final model = BoardModel(withFakeFriend: true);
    model.tickFriend(16, instant: true);
    expect(model.finished.length, 2);
    expect(model.arriving, isNull);
    // The tag still shows for a short hold, so the friend is noticed, then goes.
    expect(model.friendIsDrawing, isTrue);
    model.tickFriend(1300, instant: true);
    expect(model.friendIsDrawing, isFalse);
  });

  test('undo removes only my last line', () {
    final model = BoardModel(withFakeFriend: true);
    model.tickFriend(0, instant: true);
    model
      ..down(0.1, 0.1)
      ..move(0.2, 0.2)
      ..up();
    expect(model.finished.length, 3);
    model.undo();
    model.undo();
    expect(model.finished.length, 2);
    expect(
      model.finished.every((s) => s.author == BoardModel.friend.id),
      isTrue,
    );
  });
}
