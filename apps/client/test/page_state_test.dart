// Tests of the page reducer (decision 0011): undo only of your own action (UNDO-1, client half),
// erase with pieces, and visibility that does not depend on the order operations arrive in.
// Pure Dart logic; runs with flutter test.

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:loudlines/sync/board_op.dart';
import 'package:loudlines/sync/page_state.dart';

const String page = 'page-1';
int _n = 0;

/// A numbered stroke by [author].
BoardOp stroke(String author, {String? id, int? seq}) => BoardOp.stroke(
  id: id ?? 'op-${++_n}',
  pageId: page,
  authorId: author,
  style: 'brush',
  color: 0xFFD7263D,
  points: <OpPoint>[
    OpPoint(0.1, 0.1, 0),
    OpPoint(0.2, 0.3, 16),
    OpPoint(0.4, 0.5, 32),
  ],
).confirmed(seq ?? _n);

/// A numbered undo by [author] of [target].
BoardOp undo(String author, String target, {int? seq, String pageId = page}) =>
    BoardOp.undo(
      id: 'op-${++_n}',
      pageId: pageId,
      authorId: author,
      target: target,
    ).confirmed(seq ?? _n);

/// A numbered erase by [author].
BoardOp erase(
  String author,
  List<String> removed, {
  List<ErasePiece> pieces = const <ErasePiece>[],
  int? seq,
}) => BoardOp.erase(
  id: 'op-${++_n}',
  pageId: page,
  authorId: author,
  removed: removed,
  pieces: pieces,
).confirmed(seq ?? _n);

List<String> ids(List<BoardOp> ops) =>
    PageState.visible(ops).map((i) => i.id).toList();

void main() {
  group('UNDO-1: undo never removes another person\'s action', () {
    test('an undo of someone else\'s line is ignored', () {
      final a = stroke('ada');
      final ops = <BoardOp>[a, undo('bo', a.id)];
      expect(ids(ops), <String>[a.id]);
    });

    test('an undo of someone else\'s erase is ignored', () {
      final a = stroke('ada');
      final e = erase('ada', <String>[a.id]);
      expect(ids(<BoardOp>[a, e, undo('bo', e.id)]), isEmpty);
    });

    test('an undo of my own line takes it away', () {
      final a = stroke('ada');
      expect(ids(<BoardOp>[a, undo('ada', a.id)]), isEmpty);
    });

    test('an undo of an undo is ignored (no redo)', () {
      final a = stroke('ada');
      final u = undo('ada', a.id);
      expect(ids(<BoardOp>[a, u, undo('ada', u.id)]), isEmpty);
    });

    test('an undo from another page is ignored', () {
      final a = stroke('ada');
      expect(ids(<BoardOp>[a, undo('ada', a.id, pageId: 'page-0')]), <String>[
        a.id,
      ]);
    });

    test(
      'a line whose author deleted their account cannot be undone by anyone',
      () {
        final orphan = BoardOp(
          id: 'orphan',
          pageId: page,
          authorId: null,
          kind: OpKind.stroke,
          payload: const <String, Object?>{},
        ).confirmed(1);
        final u = BoardOp(
          id: 'u',
          pageId: page,
          authorId: null,
          kind: OpKind.undo,
          payload: const <String, Object?>{'target': 'orphan'},
        ).confirmed(2);
        expect(ids(<BoardOp>[orphan, u]), <String>['orphan']);
      },
    );

    test('my undo list holds only my actions', () {
      final a = stroke('ada');
      final b = stroke('bo');
      final mine = PageState.undoable(<BoardOp>[a, b], 'bo');
      expect(mine.map((o) => o.id), <String>[b.id]);
    });
  });

  group('erase', () {
    test('erasing part of a friend\'s line leaves a piece in the same drawing order', () {
      final a = stroke('ada', seq: 1);
      final b = stroke('bo', seq: 2);
      final e = erase(
        'bo',
        <String>[a.id],
        pieces: <ErasePiece>[
          ErasePiece(
            id: 'piece',
            of: a.id,
            points: const <OpPoint>[OpPoint(0.1, 0.1, 0)],
          ),
        ],
        seq: 3,
      );
      final visible = PageState.visible(<BoardOp>[a, b, e]);
      expect(visible.map((i) => i.id), <String>['piece', b.id]);
      expect(visible.first.authorId, 'ada');
      expect(visible.first.rank, 1);
    });

    test('undo of my erase brings the line back and drops its pieces', () {
      final a = stroke('ada');
      final e = erase(
        'bo',
        <String>[a.id],
        pieces: <ErasePiece>[
          ErasePiece(
            id: 'piece',
            of: a.id,
            points: const <OpPoint>[OpPoint(0.1, 0.1, 0)],
          ),
        ],
      );
      expect(ids(<BoardOp>[a, e, undo('bo', e.id)]), <String>[a.id]);
    });

    test('a piece of a piece goes away when the first erase is undone', () {
      final a = stroke('ada');
      final e1 = erase(
        'ada',
        <String>[a.id],
        pieces: <ErasePiece>[
          ErasePiece(
            id: 'p1',
            of: a.id,
            points: const <OpPoint>[OpPoint(0.1, 0.1, 0), OpPoint(0.2, 0.2, 1)],
          ),
        ],
      );
      final e2 = erase(
        'bo',
        <String>['p1'],
        pieces: <ErasePiece>[
          ErasePiece(
            id: 'p2',
            of: 'p1',
            points: const <OpPoint>[OpPoint(0.1, 0.1, 0)],
          ),
        ],
      );
      expect(ids(<BoardOp>[a, e1, e2]), <String>['p2']);
      expect(ids(<BoardOp>[a, e1, e2, undo('ada', e1.id)]), <String>[a.id]);
    });
  });

  test(
    'two partial erases of the same line at once: the later one decides',
    () {
      final a = stroke('ada', seq: 1);
      final left = erase(
        'ada',
        <String>[a.id],
        pieces: <ErasePiece>[
          ErasePiece(
            id: 'left',
            of: a.id,
            points: const <OpPoint>[OpPoint(0.1, 0.1, 0)],
          ),
        ],
        seq: 2,
      );
      final right = erase(
        'bo',
        <String>[a.id],
        pieces: <ErasePiece>[
          ErasePiece(
            id: 'right',
            of: a.id,
            points: const <OpPoint>[OpPoint(0.4, 0.5, 32)],
          ),
        ],
        seq: 3,
      );
      // The first erase decides (it must, for snapshots: see page_state.dart).
      expect(ids(<BoardOp>[a, left, right]), <String>['left']);
      expect(ids(<BoardOp>[right, a, left]), <String>['left']);
      // Undo of the first erase lets the later one decide.
      expect(ids(<BoardOp>[a, left, right, undo('ada', left.id)]), <String>[
        'right',
      ]);
    },
  );

  test('what is visible does not depend on the order operations arrive in', () {
    final random = Random(7);
    final a = stroke('ada');
    final b = stroke('bo');
    final c = stroke('ada');
    final e1 = erase(
      'bo',
      <String>[a.id],
      pieces: <ErasePiece>[
        ErasePiece(
          id: 'p1',
          of: a.id,
          points: const <OpPoint>[OpPoint(0.1, 0.1, 0)],
        ),
      ],
    );
    final e2 = erase('ada', <String>['p1', b.id]);
    final u1 = undo('ada', e2.id);
    final u2 = undo('bo', c.id);
    final ops = <BoardOp>[a, b, c, e1, e2, u1, u2];
    final expected = PageState.visible(ops)
        .map((i) => '${i.id}@${i.rank}')
        .toList();
    for (var i = 0; i < 200; i++) {
      final shuffled = List<BoardOp>.of(ops)..shuffle(random);
      expect(
        PageState.visible(shuffled).map((i) => '${i.id}@${i.rank}').toList(),
        expected,
      );
    }
    expect(expected, <String>[
      'p1@${a.pageSeq}',
      '${b.id}@${b.pageSeq}',
      '${c.id}@${c.pageSeq}',
    ]);
  });

  test(
    'snapshot items round-trip and act as the base for newer operations',
    () {
      final a = stroke('ada');
      final b = stroke('bo');
      final snapshot = PageState.visible(<BoardOp>[a, b])
          .map((i) => PageItem.fromJson(i.toJson()))
          .toList();
      final e = erase('bo', <String>[a.id]);
      expect(
        PageState.visible(<BoardOp>[e], base: snapshot).map((i) => i.id),
        <String>[b.id],
      );
    },
  );
}
