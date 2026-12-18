// What is visible on a page, worked out from its operations (decision 0011).
// Owns the reducer: visibility depends only on the set of operations, never on arrival order, so
// devices that hold the same operations show the same page (SYNC-2). Pure Dart, no Flutter.
// Used by the board model, the sync service, snapshots and the SYNC-2 simulation.

import 'board_op.dart';

/// Drawing order for operations the server has not numbered yet: after every numbered one.
const int pendingRankBase = 1 << 40;

/// One visible thing on the page: a line (or a piece of one), a text or a photo.
class PageItem {
  const PageItem({
    required this.id,
    required this.kind,
    required this.authorId,
    required this.rank,
    required this.payload,
    this.points = const <OpPoint>[],
    String? sourceId,
  }) : sourceId = sourceId ?? id;

  final String id;

  /// The operation that first added the line; a piece keeps its line's source.
  final String sourceId;

  /// stroke, text or photo. A piece left by an erase is a stroke.
  final OpKind kind;
  final String? authorId;

  /// Drawing order: the page_seq of the operation that first added the line. Pieces keep
  /// their line's rank, so erasing part of a line never lifts it above newer lines.
  final int rank;

  /// The add operation's payload (style and color for a line, text or photo fields).
  final Map<String, Object?> payload;
  final List<OpPoint> points;

  String? get style => payload['style'] as String?;
  int? get color => (payload['color'] as num?)?.toInt();

  /// The same item with other points: a piece of this line.
  PageItem piece(String pieceId, List<OpPoint> piecePoints) => PageItem(
    id: pieceId,
    sourceId: sourceId,
    kind: kind,
    authorId: authorId,
    rank: rank,
    payload: payload,
    points: piecePoints,
  );

  /// The snapshot form.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    if (sourceId != id) 'source': sourceId,
    'kind': kind.name,
    'author_id': authorId,
    'rank': rank,
    'payload': payload,
    if (points.isNotEmpty)
      'points': <List<num>>[for (final p in points) p.toJson()],
  };

  /// Reads the snapshot form.
  static PageItem fromJson(Map<String, Object?> json) => PageItem(
    id: json['id'] as String,
    sourceId: json['source'] as String?,
    kind: OpKind.values.byName(json['kind'] as String),
    authorId: json['author_id'] as String?,
    rank: (json['rank'] as num).toInt(),
    payload: Map<String, Object?>.from(json['payload'] as Map),
    points: <OpPoint>[
      for (final p in (json['points'] as List? ?? const <Object?>[]))
        OpPoint.fromJson(p),
    ],
  );
}

/// The reducer and the questions the board asks about a page's operations.
class PageState {
  PageState._();

  /// The drawing order of [op]: its page_seq, or after all numbered ones in [pendingIndex] order.
  static int rankOf(BoardOp op, int pendingIndex) =>
      op.pageSeq ?? pendingRankBase + pendingIndex;

  /// Ids of operations that an undo takes back. An undo counts only when its target is on the
  /// same page, is not itself an undo, and has the same author (UNDO-1).
  static Set<String> undoneIds(Iterable<BoardOp> ops) {
    final byId = <String, BoardOp>{for (final op in ops) op.id: op};
    final undone = <String>{};
    for (final op in byId.values) {
      final target = byId[op.undoTarget];
      if (target == null) continue;
      if (target.kind == OpKind.undo) continue;
      if (target.pageId != op.pageId) continue;
      if (target.authorId == null || target.authorId != op.authorId) continue;
      undone.add(target.id);
    }
    return undone;
  }

  /// The visible items of a page, in drawing order (lowest rank first, then by id).
  /// [base] are items from a snapshot; [ops] are the operations after it, numbered or pending.
  /// Pending operations must come in the order they were made (their rank follows that order).
  static List<PageItem> visible(
    List<BoardOp> ops, {
    List<PageItem> base = const <PageItem>[],
  }) {
    final undone = undoneIds(ops);
    final live = <BoardOp>[
      for (final op in ops)
        if (!undone.contains(op.id)) op,
    ];

    // Every item that was added by an operation that counts, removed or not.
    final items = <String, PageItem>{for (final item in base) item.id: item};
    final rankById = <String, int>{};
    var pendingIndex = 0;
    for (final op in ops) {
      final rank = rankOf(op, op.isConfirmed ? 0 : pendingIndex++);
      rankById[op.id] = rank;
      if (undone.contains(op.id)) continue;
      if (op.kind == OpKind.stroke ||
          op.kind == OpKind.text ||
          op.kind == OpKind.photo) {
        items[op.id] = PageItem(
          id: op.id,
          kind: op.kind,
          authorId: op.authorId,
          rank: rank,
          payload: op.payload,
          points: op.points,
        );
      }
    }

    // Pieces: added once the item they came from is known. Repeat until nothing changes, so a
    // piece of a piece works whatever order its erases are listed in.
    // When two people erase parts of the same line at once, only the later erase's pieces count;
    // keeping both would bring the whole line back (reviewer, Phase 4). "Later" is the highest
    // rank, then the id, so every device picks the same erase.
    final latestEraseOf = <String, BoardOp>{};
    for (final op in live) {
      for (final piece in op.pieces) {
        final current = latestEraseOf[piece.of];
        if (current == null || _isLater(op, current, rankById)) {
          latestEraseOf[piece.of] = op;
        }
      }
    }
    final pieces = <ErasePiece>[
      for (final op in live)
        for (final piece in op.pieces)
          if (identical(latestEraseOf[piece.of], op)) piece,
    ];
    var added = true;
    while (added) {
      added = false;
      for (final piece in pieces) {
        if (items.containsKey(piece.id)) continue;
        final from = items[piece.of];
        if (from == null) continue;
        items[piece.id] = from.piece(piece.id, piece.points);
        added = true;
      }
    }

    final removed = <String>{for (final op in live) ...op.removedIds};
    final result = <PageItem>[
      for (final item in items.values)
        if (!removed.contains(item.id)) item,
    ];
    result.sort((a, b) {
      final byRank = a.rank.compareTo(b.rank);
      return byRank != 0 ? byRank : a.id.compareTo(b.id);
    });
    return result;
  }

  /// True when [a] comes after [b] in drawing order (rank, then id).
  static bool _isLater(BoardOp a, BoardOp b, Map<String, int> rankById) {
    final byRank = rankById[a.id]!.compareTo(rankById[b.id]!);
    return byRank != 0 ? byRank > 0 : a.id.compareTo(b.id) > 0;
  }

  /// My operations that undo can still take back, oldest first, at most [depth] of them.
  static List<BoardOp> undoable(
    List<BoardOp> ops,
    String me, {
    int depth = 50,
  }) {
    final undone = undoneIds(ops);
    final mine = <BoardOp>[
      for (final op in ops)
        if (op.authorId == me &&
            op.kind != OpKind.undo &&
            !undone.contains(op.id))
          op,
    ];
    return mine.length <= depth ? mine : mine.sublist(mine.length - depth);
  }
}
