// Unit tests of the sync engine's hard cases (reviewer, Phase 4): a line drawn while a send hangs is
// saved at once, undone lines stay undone across a clear, drawing works when the app starts offline,
// refusals and network losses are told apart, and undo reaches only this device's last 50 actions.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:loudlines/sync/board_op.dart';
import 'package:loudlines/sync/page_state.dart';
import 'package:loudlines/sync/sync_engine.dart';

import 'support/fake_op_server.dart';

/// A link whose inserts wait until [release] is called, like a very slow network.
class HangingLink extends FakeLink {
  HangingLink(super.server);

  Completer<void>? _gate;

  void hold() => _gate = Completer<void>();
  void release() => _gate?.complete();

  @override
  Future<InsertResult> insert(String boardId, BoardOp op) async {
    final gate = _gate;
    if (gate != null) await gate.future;
    return super.insert(boardId, op);
  }
}

/// A link that refuses every insert for good, as a view-only board does.
class RefusingLink extends FakeLink {
  RefusingLink(super.server);

  @override
  Future<InsertResult> insert(String boardId, BoardOp op) async =>
      const InsertResult(InsertOutcome.refused);
}

final List<OpPoint> _points = <OpPoint>[
  const OpPoint(0.1, 0.1, 0),
  const OpPoint(0.2, 0.2, 16),
  const OpPoint(0.3, 0.3, 32),
  const OpPoint(0.4, 0.4, 48),
];

BoardOp _line(SyncEngine e) =>
    e.newStroke(style: 'brush', color: 0xFF000000, points: _points);

SyncEngine _engine(OpServer server, OutboxStore store, {String me = 'ada'}) =>
    SyncEngine(boardId: 'board', me: me, server: server, store: store);

void main() {
  test(
    'a line drawn while an earlier send hangs is in the outbox at once',
    () async {
      final server = FakeServer('board');
      final link = HangingLink(server);
      final store = MemoryOutbox();
      final e = _engine(link, store);
      await e.open();
      link.hold();
      final first = _line(e);
      unawaited(e.add(first));
      final second = _line(e);
      unawaited(e.add(second));
      await Future<void>.delayed(Duration.zero);
      final saved = await store.load('board');
      expect(saved.pending.map((o) => o.id), <String>[first.id, second.id]);
      link.release();
    },
  );

  test(
    'a line undone offline does not come back after someone clears the board',
    () async {
      final server = FakeServer('board');
      final link = FakeLink(server);
      final e = _engine(link, MemoryOutbox());
      await e.open();
      link.online = false;
      final kept = _line(e);
      await e.add(kept);
      await e.add(_line(e));
      await e.undo(); // takes back the second line
      server.clearPage(server.livePage);
      link.online = true;
      await e.resume();
      final onNewPage = server.opsByPage[server.livePage]!;
      expect(onNewPage.where((o) => o.kind == OpKind.stroke), hasLength(1));
      expect(e.visible, hasLength(1));
      expect(e.pending, isEmpty);
    },
  );

  test(
    'a part I erased offline stays erased after a clear: only the piece moves',
    () async {
      final server = FakeServer('board');
      final link = FakeLink(server);
      final e = _engine(link, MemoryOutbox());
      await e.open();
      link.online = false;
      final line = _line(e);
      await e.add(line);
      await e.add(
        e.newErase(
          removed: <String>[line.id],
          pieces: <ErasePiece>[
            ErasePiece(
              id: e.ids.next(),
              of: line.id,
              points: _points.sublist(0, 2),
            ),
          ],
        ),
      );
      server.clearPage(server.livePage);
      link.online = true;
      await e.resume();
      final strokes = server.opsByPage[server.livePage]!
          .where((o) => o.kind == OpKind.stroke)
          .toList();
      expect(strokes, hasLength(1));
      expect(strokes.single.points, hasLength(2));
    },
  );

  test(
    'drawing works when the app starts offline with an empty outbox',
    () async {
      final server = FakeServer('board');
      final link = FakeLink(server);
      final store = MemoryOutbox();
      await _engine(
        link,
        store,
      ).open(); // seen online once: the live page is remembered
      link.online = false;
      final restarted = _engine(link, store);
      await restarted.open();
      final line = _line(restarted);
      await restarted.add(line);
      expect(restarted.visible.map((i) => i.id), <String>[line.id]);
      link.online = true;
      await restarted.resume();
      expect(server.opsByPage[server.livePage]!.map((o) => o.id), <String>[
        line.id,
      ]);
    },
  );

  test(
    'a refused line leaves the outbox and is reported; an offline one stays',
    () async {
      final server = FakeServer('board');
      final refusedOps = <BoardOp>[];
      final refusing = _engine(RefusingLink(server), MemoryOutbox())
        ..onRefused = refusedOps.add;
      await refusing.open();
      await refusing.add(_line(refusing));
      expect(refusing.pending, isEmpty);
      expect(refusedOps, hasLength(1));

      final link = FakeLink(server);
      final offline = _engine(link, MemoryOutbox());
      await offline.open();
      link.online = false;
      await offline.add(_line(offline));
      expect(offline.pending, hasLength(1));
    },
  );

  test('undo reaches only my last 50 actions on this device', () async {
    final server = FakeServer('board');
    final e = _engine(FakeLink(server), MemoryOutbox());
    await e.open();
    final lines = <BoardOp>[];
    for (var i = 0; i < 51; i++) {
      final line = _line(e);
      lines.add(line);
      await e.add(line);
    }
    var undos = 0;
    while (await e.undo()) {
      undos++;
    }
    expect(undos, 50);
    expect(e.visible.map((i) => i.id), <String>[lines.first.id]);
  });

  test(
    'after an app restart, undo does not reach actions from before',
    () async {
      final server = FakeServer('board');
      final link = FakeLink(server);
      final store = MemoryOutbox();
      final e = _engine(link, store);
      await e.open();
      await e.add(_line(e));
      final restarted = _engine(link, store);
      await restarted.open();
      expect(await restarted.undo(), isFalse);
      expect(PageState.visible(restarted.all), hasLength(1));
    },
  );
}
