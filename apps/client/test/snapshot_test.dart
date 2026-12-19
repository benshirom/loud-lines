// Tests of snapshots (sync rule 10, decision 0011): a page opened from a snapshot plus newer
// operations shows exactly what a full replay shows, also when two people erase the same line at
// once; undo stops at the snapshot, which lags behind the newest operations; broken snapshots are
// ignored; snapshot items stay small. Uses the fake server, which keeps snapshots like save_snapshot.

import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:loudlines/sync/board_op.dart';
import 'package:loudlines/sync/page_state.dart';
import 'package:loudlines/sync/sync_engine.dart';

import 'support/fake_op_server.dart';

/// An engine on [server] for [me] that writes a snapshot every [every] operations, 3 behind.
SyncEngine engineFor(FakeServer server, String me, {int every = 20}) =>
    SyncEngine(
      boardId: server.boardId,
      me: me,
      server: FakeLink(server),
      store: MemoryOutbox(),
      ids: IdMaker(Random(me.hashCode)),
      snapshotEvery: every,
      snapshotLag: 3,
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

/// Both devices erase the same line at the same moment, before either sees the other's erase: each
/// one whole or in part, picked at random. This is where snapshots and full replays used to differ.
Future<void> eraseAtOnce(SyncEngine ada, SyncEngine bo, Random r) async {
  final shared = ada.visible.where((i) => i.points.length >= 4).toList();
  if (shared.isEmpty) return;
  final item = shared[r.nextInt(shared.length)];
  List<ErasePiece> piecesOf(SyncEngine e, int from, int to) => r.nextBool()
      ? <ErasePiece>[
          ErasePiece(
            id: e.ids.next(),
            of: item.id,
            points: item.points.sublist(from, to),
          ),
        ]
      : const <ErasePiece>[]; // whole-line erase
  final links = <FakeLink>[ada.server as FakeLink, bo.server as FakeLink];
  for (final l in links) {
    l.online = false;
  }
  await ada.add(
    ada.newErase(removed: <String>[item.id], pieces: piecesOf(ada, 0, 2)),
  );
  await bo.add(
    bo.newErase(
      removed: <String>[item.id],
      pieces: piecesOf(bo, 2, item.points.length),
    ),
  );
  for (final l in links) {
    l.online = true;
  }
  await ada.resume();
  await bo.resume();
  await ada.resume();
}

/// A link whose newest snapshot did not read (the Supabase adapter then returns null).
class BrokenSnapshotLink extends FakeLink {
  BrokenSnapshotLink(super.server);

  @override
  Future<PageSnapshot?> latestSnapshot(String pageId) async => null;
}

void main() {
  test('opening from a snapshot equals a full replay, with erases at once (50 boards)', () async {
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
        await eraseAtOnce(ada, bo, r);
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
      expect(late.base, isNotEmpty, reason: 'run $run opened from a snapshot');
      expect(
        late.confirmed.length,
        lessThan(server.opsByPage[page]!.length),
        reason: 'run $run fetched only newer operations',
      );
      expect(key(late.visible), truth, reason: 'run $run: snapshot open');
      expect(key(ada.visible), truth, reason: 'run $run: ada after folding');
      expect(key(bo.visible), truth, reason: 'run $run: bo after folding');
    }
  });

  test('undo stops at the snapshot, which lags behind the newest operations', () async {
    final server = FakeServer('board');
    // One snapshot only (retry after an hour), so the undos below do not trigger another fold.
    final ada = SyncEngine(
      boardId: 'board',
      me: 'ada',
      server: FakeLink(server),
      store: MemoryOutbox(),
      snapshotEvery: 3,
      snapshotLag: 3,
      snapshotRetry: const Duration(hours: 1),
    );
    await ada.open();
    final r = Random(1);
    for (var n = 0; n < 8; n++) {
      await ada.add(ada.newStroke(style: 'brush', color: 1, points: line(r)));
    }
    await ada.resume();
    final held = server.snapshots[server.livePage]!.last.uptoSeq;
    expect(held, lessThanOrEqualTo(8 - 3), reason: 'the snapshot lags 3');
    // Undo takes back only operations after the snapshot: at least the last 3.
    var undone = 0;
    while (await ada.undo()) {
      undone++;
    }
    await ada.resume();
    expect(undone, 8 - held);
    expect(undone, greaterThanOrEqualTo(3));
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
    server
      ..insert(
        BoardOp.stroke(
          id: 's1',
          pageId: page,
          authorId: 'ada',
          style: 'brush',
          color: 1,
          points: line(Random(2)),
        ),
      )
      ..insert(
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
      SyncEngine makeAda() => SyncEngine(
        boardId: 'board',
        me: 'ada',
        server: link,
        store: store,
        snapshotEvery: 100000,
      );
      var ada = makeAda();
      await ada.open();
      link.loseAnswer =
          1; // the line lands, the answer is lost: it stays in the outbox
      await ada.add(ada.newStroke(style: 'brush', color: 1, points: line(r)));
      expect(ada.pending, hasLength(1));
      // Others draw and a snapshot is written past my line.
      final bo = engineFor(server, 'bo', every: 3);
      await bo.open();
      await scribble(bo, r, 10);
      await bo.resume();
      expect(server.snapshots[server.livePage], isNotEmpty);
      // My app restarts and opens from the snapshot.
      link.loseAnswer = 0;
      ada = makeAda();
      final before = link.requests;
      await ada.open();
      expect(ada.pending, isEmpty);
      expect(
        key(ada.visible),
        key(PageState.visible(server.opsByPage[server.livePage]!)),
      );
      expect(
        link.requests - before,
        lessThan(10),
        reason: 'asked by id, not the whole page',
      );
    },
  );

  test('a snapshot that does not read is ignored: the page opens from its operations', () async {
    final server = FakeServer('board');
    final ada = engineFor(server, 'ada', every: 100000);
    await ada.open();
    await ada.add(
      ada.newStroke(style: 'brush', color: 1, points: line(Random(4))),
    );
    final cy = SyncEngine(
      boardId: 'board',
      me: 'cy',
      server: BrokenSnapshotLink(server),
      store: MemoryOutbox(),
    );
    await cy.open();
    expect(cy.visible, hasLength(1));
  });

  test(
    'snapshot items carry no duplicate points; erased markers carry none',
    () {
      final r = Random(5);
      final s = BoardOp.stroke(
        id: 's',
        pageId: 'p',
        authorId: 'a',
        style: 'brush',
        color: 1,
        points: line(r),
      ).confirmed(1);
      final e = BoardOp.erase(
        id: 'e',
        pageId: 'p',
        authorId: 'a',
        removed: <String>['s'],
        pieces: <ErasePiece>[
          ErasePiece(id: 'k', of: 's', points: s.points.sublist(0, 2)),
        ],
      ).confirmed(2);
      final items = PageState.snapshot(<BoardOp>[s, e]);
      final marker = items.firstWhere((i) => i.id == 's');
      final piece = items.firstWhere((i) => i.id == 'k');
      expect(marker.gone, isTrue);
      expect(marker.pieced, isTrue);
      expect(marker.points, isEmpty);
      expect(marker.toJson()['payload'], isNot(contains('points')));
      expect(piece.points, hasLength(2));
      expect(piece.toJson()['payload'], isNot(contains('points')));
      expect(PageState.visible(<BoardOp>[s, e]).map((i) => i.id), <String>[
        'k',
      ]);
    },
  );
}
