// Tests that texts on the board show and go away at once, though they are not in the tiles.
// Owns pixel checks of BoardView's baked layer after addText and undo (review M1, 2026-12-19).
// Run with the other app tests (flutter test).

import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loudlines/board/board_model.dart';
import 'package:loudlines/board/board_view.dart';

void main() {
  final key = GlobalKey();

  /// The alpha value of the painted board at pixel (x, y).
  Future<int> alphaAt(WidgetTester tester, int x, int y) async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(key),
    );
    final image = (await tester.runAsync(() => boundary.toImage()))!;
    final bytes = (await tester.runAsync(
      () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
    ))!;
    final alpha = bytes.getUint8((y * image.width + x) * 4 + 3);
    image.dispose();
    return alpha;
  }

  /// An empty demo board, 400 x 640 pixels (one board width is 400 px).
  Future<BoardModel> pumpBoard(WidgetTester tester) async {
    final model = BoardModel(withFakeFriend: false);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(size: Size(400, 640)),
          child: Align(
            alignment: Alignment.topLeft,
            child: RepaintBoundary(
              key: key,
              child: SizedBox(
                width: 400,
                height: 640,
                child: BoardView(model: model),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return model;
  }

  testWidgets(
    'a new text shows at once, and an undone text goes away at once',
    (tester) async {
      final model = await pumpBoard(tester);
      expect(await alphaAt(tester, 45, 135), 0);
      // The demo places a first text at about x 0.08, y 0.3 board widths.
      expect(model.addText('HHHHHH', 0.08), isTrue);
      await tester.pump();
      expect(
        await alphaAt(tester, 45, 135),
        greaterThan(0),
        reason: 'text shows',
      );
      model.undo();
      await tester.pump();
      expect(await alphaAt(tester, 45, 135), 0, reason: 'undone text is gone');
    },
  );
}
