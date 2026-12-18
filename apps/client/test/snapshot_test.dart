// Tests of snapshots (sync rule 10, decision 0011): a page opened from a snapshot plus newer
// operations shows exactly what a full replay shows; undo stops at the snapshot; the fold keeps
// memory small. Uses the fake server, which keeps snapshots like save_snapshot.

import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:loudlines/sync/board_op.dart';
import 'package:loudlines/sync/page_state.dart';
import 'package:loudlines/sync/sync_engine.dart';

import 'support/fake_op_server.dart';

/// An engine on [server] for [me] that writes a snapshot every [every] operations.
SyncEngine engineFor(FakeServer server, String me, {int every = 20}) =>
    SyncEngine(
      boardId: server.boardId,
      me: me,
      server: FakeLink(server),
      store: MemoryOutbox(),
      ids: IdMaker(Random(me.hashCode)),
      snapshotEvery: every,
      snapshotRetry: Duration.zero,
    );

/// The page as a string: ids, ranks and points, for exact comparison.
String key(List<PageItem> items) => items
    .map(
      (i) =>
          '${i.id}@${i.rank}:${jsonEncode([for (final p in i.points) p.toJson()])}',
    )
    .join('|');

/// A random line.
List<OpPoint> line(Random r) => <OpPoint>[
  for (var k = 0; k < 6; k++)
    OpPoint(r.nextDouble(), r.nextDouble() * 1.6, k * 8),
];

/// [count] random actions by [e]: lines, part erases, whole erases and undos.
Future<void> scribble(SyncEngine e, Random r, int count) async {
  for (var n = 0; n < count; n++) {
    final roll = r.nextDouble();
    final items = e.visible;
    if (roll < 0.55 || items.isEmpty) {
      await e.add(e.newStroke(style: 'brush', color: 1, points: line(r)));
    } else if (roll < 0.8) {
      final item = items[r.nextInt(items.length)];
      final half = item.points.length ~/ 2;
      await e.add(
        e.newErase(
          removed: <String>[item.id],
          pieces: half >= 2
              ? <ErasePiece>[
                  ErasePiece(
                    id: e.ids.next(),
                    of: item.id,
                    points: item.points.sublist(0, half),
                  ),
                ]
              : const <ErasePiece>[],
        ),
      );
    } else {
      await e.undo();
    }
  }
}

void main() {
  test(
    'opening from a snapshot equals a full replay (50 random boards)',
    () async {
      for (var run = 0; run < 50; run++) {
        final r = Random(run);
        final server = FakeServer('board');
        final ada = engineFor(server, 'ada');
        final bo = engineFor(server, 'bo');
        await ada.open();
        await bo.open();
        for (var round = 0; round < 6; round++) {
          await scribble(ada, r, 15);
          await scribble(bo, r, 15);
          await ada.resume();
          await bo.resume();
        }
        final page = server.livePage;
        final truth = key(PageState.visible(server.opsByPage[page]!));
        expect(
          server.snapshots[page],
          isNotEmpty,
          reason: 'run $run wrote snapshots',
        );

        final late = engineFor(server, 'cy', every: 100000);
        await late.open();
        expect(
          late.base,
          isNotEmpty,
          reason: 'run $run opened from a snapshot',
        );
        expect(
          late.confirmed.length,
          lessThan(server.opsByPage[page]!.length),
          reason: 'run $run fetched only newer operations',
        );
        expect(key(late.visible), truth, reason: 'run $run: snapshot open');
        expect(key(ada.visible), truth, reason: 'run $run: ada after folding');
        expect(key(bo.visible), truth, reason: 'run $run: bo after folding');
      }
    },
  );

  test('undo stops at the snapshot, on the device and on the server', () async {
    final server = FakeServer('board');
    final ada = engineFor(server, 'ada', every: 3);
    await ada.open();
    final r = Random(1);
    for (var n = 0; n < 4; n++) {
      await ada.add(ada.newStroke(style: 'brush', color: 1, points: line(r)));
    }
    await ada.resume();
    final held = server.snapshots[server.livePage]!.last.uptoSeq;
    expect(held, greaterThanOrEqualTo(3));
    // Undo takes back only operations after the snapshot.
    var undone = 0;
    while (await ada.undo()) {
      undone++;
    }
    await ada.resume();
    expect(undone, 4 - held);
    expect(ada.visible, hasLength(held));
    // The server refuses an undo of an operation the snapshot holds.
    final old = server.opsByPage[server.livePage]!.first;
    final result = server.insert(
      BoardOp.undo(
        id: 'u-old',
        pageId: server.livePage,
        authorId: 'ada',
        target: old.id,
      ),
    );
    expect(result.outcome, InsertOutcome.refused);
  });

  test('a snapshot is not kept when a later undo takes back what it holds', () {
    final server = FakeServer('board');
    final page = server.livePage;
    server.insert(
      BoardOp.stroke(
        id: 's1',
        pageId: page,
        authorId: 'ada',
        style: 'brush',
        color: 1,
        points: line(Random(2)),
      ),
    );
    server.insert(
      BoardOp.undo(id: 'u1', pageId: page, authorId: 'ada', target: 's1'),
    );
    expect(server.saveSnapshot(page, 1, const <PageItem>[]), isFalse);
    expect(server.saveSnapshot(page, 2, const <PageItem>[]), isTrue);
  });

  test(
    'my unsent line that landed before the snapshot is not sent forever',
    () async {
      final server = FakeServer('board');
      final store = MemoryOutbox();
      final r = Random(3);
      final link = FakeLink(server);
      var ada = SyncEngine(
        boardId: 'board',
        me: 'ada',
        server: link,
        store: store,
        snapshotEvery: 100000,
      );
      await ada.open();
      link.loseAnswer =
          1; // the line lands, the answer is lost: it stays in the outbox
      await ada.add(ada.newStroke(style: 'brush', color: 1, points: line(r)));
      expect(ada.pending, hasLength(1));
      // Others draw and a snapshot is written past my line.
      final bo = engineFor(server, 'bo', every: 3);
      await bo.open();
      await scribble(bo, r, 6);
      await bo.resume();
      expect(server.snapshots[server.livePage], isNotEmpty);
      // My app restarts and opens from the snapshot.
      link.loseAnswer = 0;
      ada = SyncEngine(
        boardId: 'board',
        me: 'ada',
        server: link,
        store: store,
        snapshotEvery: 100000,
      );
      await ada.open();
      expect(ada.pending, isEmpty);
      expect(
        key(ada.visible),
        key(PageState.visible(server.opsByPage[server.livePage]!)),
      );
    },
  );
}
