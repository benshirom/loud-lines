// Tests of BoardModel in synced mode (decision 0012): two boards on one fake server, with fake live
// channels. Drawing, part erase, whole-line erase, undo and a friend's live line, end to end through
// the real SyncEngine and LiveSession.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:loudlines/board/board_model.dart';
import 'package:loudlines/sync/board_opener.dart';
import 'package:loudlines/sync/live_channel.dart';
import 'package:loudlines/sync/live_session.dart';
import 'package:loudlines/sync/sync_engine.dart';

import 'support/fake_live_link.dart';
import 'support/fake_op_server.dart';

/// One device: a synced board model on [server] as user [me].
Future<(BoardModel, LiveSession, FakeLiveLink)> device(
  FakeServer server,
  String me,
) async {
  final link = FakeLiveLink();
  final session = LiveSession(
    engine: SyncEngine(
      boardId: server.boardId,
      me: me,
      server: FakeLink(server),
      store: MemoryOutbox(),
    ),
    link: link,
    batchEvery: const Duration(milliseconds: 20),
  );
  final model = BoardModel(withFakeFriend: false);
  await model.attach(session, title: 'Test board');
  return (model, session, link);
}

/// Draws a straight line from ([x0], [y]) to ([x1], [y]) with 20 points.
void drawLine(BoardModel model, double x0, double x1, double y) {
  model.down(x0, y);
  for (var i = 1; i <= 20; i++) {
    model.move(x0 + (x1 - x0) * i / 20, y);
  }
  model.up();
}

/// Lets queued sends finish.
Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 50));

void main() {
  test(
    'my line is stored on the server and seen by the other device',
    () async {
      final server = FakeServer('board');
      final (ada, _, _) = await device(server, 'ada');
      final (bo, boSession, _) = await device(server, 'bo');
      drawLine(ada, 0.1, 0.9, 0.5);
      expect(ada.finished, hasLength(1));
      expect(ada.live, isNull);
      await settle();
      await boSession.engine.resume();
      await settle();
      expect(bo.finished, hasLength(1));
      expect(bo.finished.single.author, 'ada');
      expect(bo.finished.single.points, hasLength(21));
      expect(ada.boardTitle, 'Test board');
    },
  );

  test(
    'part erase sends one erase: pieces are left, on both devices',
    () async {
      final server = FakeServer('board');
      final (ada, _, _) = await device(server, 'ada');
      final (bo, boSession, _) = await device(server, 'bo');
      drawLine(ada, 0.1, 0.9, 0.5);
      await settle();
      ada
        ..pickEraser(Tool.erasePart)
        ..down(0.5, 0.3)
        ..move(0.5, 0.5)
        ..move(0.5, 0.7)
        ..up();
      expect(ada.finished, hasLength(2), reason: 'two pieces left');
      await settle();
      await boSession.engine.resume();
      await settle();
      expect(bo.finished, hasLength(2));
      final ops = server.opsByPage[server.pages.last]!;
      expect(ops.where((o) => o.kind.name == 'erase'), hasLength(1));
    },
  );

  test(
    'erasing a piece made earlier in the same gesture sends only the original',
    () async {
      final server = FakeServer('board');
      final (ada, adaSession, _) = await device(server, 'ada');
      drawLine(ada, 0.1, 0.9, 0.5);
      await settle();
      ada
        ..pickEraser(Tool.erasePart)
        ..down(0.3, 0.3)
        ..move(0.3, 0.7)
        ..up();
      await settle();
      // One gesture crossing two pieces of the line, and a piece of a piece.
      ada
        ..down(0.6, 0.3)
        ..move(0.6, 0.7)
        ..move(0.75, 0.7)
        ..move(0.75, 0.3);
      // What the gesture shows on screen, before the erase operation exists (reviewer, Phase 4).
      // Pieces of one line share its drawing rank, so compare by id, not by order.
      final before = <String?, int>{
        for (final l in ada.finished) l.id: l.points.length,
      };
      expect(
        before.length,
        greaterThan(2),
        reason: 'a piece of a piece was made',
      );
      ada.up();
      await settle();
      await adaSession.engine.resume();
      await settle();
      // The engine's view after the round trip equals what the gesture showed.
      expect(<String?, int>{
        for (final l in ada.finished) l.id: l.points.length,
      }, before);
    },
  );

  test('whole-line erase and undo bring the line back', () async {
    final server = FakeServer('board');
    final (ada, _, _) = await device(server, 'ada');
    drawLine(ada, 0.1, 0.9, 0.5);
    await settle();
    ada
      ..pickEraser(Tool.eraseLine)
      ..down(0.5, 0.45)
      ..move(0.5, 0.55)
      ..up();
    expect(ada.finished, isEmpty);
    ada.undo();
    await settle();
    expect(ada.finished, hasLength(1));
  });

  test("the eraser works on a friend's line too (PLAN.md section 1)", () async {
    final server = FakeServer('board');
    final (ada, _, _) = await device(server, 'ada');
    final (bo, boSession, _) = await device(server, 'bo');
    drawLine(ada, 0.1, 0.9, 0.5);
    await settle();
    await boSession.engine.resume();
    bo
      ..pickEraser(Tool.eraseLine)
      ..down(0.5, 0.45)
      ..move(0.5, 0.55)
      ..up();
    expect(bo.finished, isEmpty);
    await settle();
    final ops = server.opsByPage[server.pages.last]!;
    expect(ops.where((o) => o.kind.name == 'erase'), hasLength(1));
  });

  test(
    'nothing can be drawn while the synced board is still opening',
    () async {
      final model = BoardModel(withFakeFriend: false, waitForBoard: true);
      model.down(0.1, 0.1);
      expect(model.live, isNull);
      model.up();
      expect(model.finished, isEmpty);
    },
  );

  test(
    'detach empties the screen and stops drawing until the next board',
    () async {
      final server = FakeServer('board');
      final (ada, _, _) = await device(server, 'ada');
      drawLine(ada, 0.1, 0.9, 0.5);
      await ada.detach();
      expect(ada.finished, isEmpty);
      expect(ada.boardTitle, isNull);
      ada.down(0.2, 0.2);
      expect(ada.live, isNull);
    },
  );

  test('a clear reaches the friend at once through the next batch', () async {
    final server = FakeServer('board');
    final (ada, _, adaLink) = await device(server, 'ada');
    final (bo, boSession, boLink) = await device(server, 'bo');
    drawLine(ada, 0.1, 0.9, 0.5);
    await settle();
    await boSession.engine.resume();
    expect(bo.finished, hasLength(1));
    adaLink.sent.clear();
    expect(await ada.clearBoard(), ClearResult.done);
    await settle(); // a batch tick carries the hint
    final hint = adaLink.sent.firstWhere((b) => b['op'] != null);
    boLink.incoming.add(LiveMessage('pts', 'ada', hint));
    await settle();
    expect(bo.finished, isEmpty);
  });

  test('a pen line still down is finished when the eraser is picked', () async {
    final server = FakeServer('board');
    final (ada, _, _) = await device(server, 'ada');
    ada
      ..down(0.1, 0.5)
      ..move(0.5, 0.5)
      ..pickEraser(Tool.eraseLine);
    expect(ada.live, isNull);
    expect(ada.finished, hasLength(1));
  });

  test('each user has their own outbox folder', () {
    final root = Directory('outbox');
    expect(userFolder(root, 'ada').path, isNot(userFolder(root, 'bo').path));
  });

  test(
    "a friend's live line shows while drawn and goes when it lands",
    () async {
      final server = FakeServer('board');
      final (bo, boSession, boLink) = await device(server, 'bo');
      boLink.incoming.add(
        const LiveMessage('pts', 'ada', <String, Object?>{
          'l': <Object?>[
            <String, Object?>{
              'id': '00000000-0000-4000-8000-000000000001',
              'p': <Object?>[
                <num>[0.1, 0.1, 0],
                <num>[0.2, 0.2, 8],
              ],
              'st': 'marker',
              'c': 0xFF1F4E9C,
            },
          ],
        }),
      );
      await settle();
      expect(bo.friendsLive, hasLength(1));
      expect(bo.friendIsDrawing, isTrue);
      expect(bo.friendsLive.single.style.name, 'marker');
      // The stroke operation with the same id lands through sync.
      final (ada, adaSession, _) = await device(server, 'ada');
      ada.down(0.1, 0.1);
      final id = adaSession.currentLineId!;
      ada.up();
      await settle();
      // Simulate the live line having had the id of ada's real stroke.
      boLink.incoming.add(
        LiveMessage('pts', 'ada', <String, Object?>{
          'l': <Object?>[
            <String, Object?>{
              'id': id,
              'p': <Object?>[
                <num>[0.1, 0.1, 0],
              ],
            },
          ],
        }),
      );
      await settle();
      expect(bo.friendsLive, hasLength(2));
      await boSession.engine.resume();
      await settle();
      expect(bo.friendsLive.map((l) => l.id), isNot(contains(id)));
    },
  );

  test('presence: the friend is here only while the channel says so', () async {
    final server = FakeServer('board');
    final (bo, _, boLink) = await device(server, 'bo');
    boLink.others = false;
    expect(bo.friendIsHere, isFalse);
    boLink.others = true;
    expect(bo.friendIsHere, isTrue);
  });

  test('detach stops the session', () async {
    final server = FakeServer('board');
    final (ada, _, adaLink) = await device(server, 'ada');
    await ada.detach();
    expect(adaLink.joined, isFalse);
    expect(ada.synced, isFalse);
  });
}
