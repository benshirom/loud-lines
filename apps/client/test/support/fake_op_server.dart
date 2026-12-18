// A fake board server for the sync tests: numbers page_seq per page, refuses what the real server
// refuses (decision 0011), and can lose requests or answers on purpose.
// Owns the fake server state and one network link per simulated device.
// Used by test/sync2_test.dart and test/sync_engine_test.dart.

import 'dart:math';

import 'package:loudlines/sync/board_op.dart';
import 'package:loudlines/sync/sync_engine.dart';

/// The server: pages of one board and their numbered operations.
class FakeServer {
  FakeServer(this.boardId) {
    _openPage();
  }

  final String boardId;
  final List<String> pages = <String>[];
  final Map<String, List<BoardOp>> opsByPage = <String, List<BoardOp>>{};
  final Map<String, BoardOp> _byId = <String, BoardOp>{};
  int _pageNumber = 0;

  String get livePage => pages.last;

  /// Every stored operation on every page.
  Iterable<BoardOp> get allOps => opsByPage.values.expand((ops) => ops);

  void _openPage() {
    final id = 'page-${++_pageNumber}';
    pages.add(id);
    opsByPage[id] = <BoardOp>[];
  }

  /// Stores [op] in the same order of checks as the real triggers: the undo rule
  /// (check_operation), then the closed page, then the known id (number_operation).
  InsertResult insert(BoardOp op) {
    if (op.kind == OpKind.undo) {
      final target = _byId[op.undoTarget];
      if (target == null ||
          target.pageId != op.pageId ||
          target.kind == OpKind.undo ||
          target.authorId != op.authorId) {
        return const InsertResult(InsertOutcome.refused);
      }
    }
    if (op.pageId != livePage) {
      return const InsertResult(InsertOutcome.pageClosed);
    }
    if (_byId.containsKey(op.id)) {
      return const InsertResult(InsertOutcome.duplicate);
    }
    final list = opsByPage[op.pageId]!;
    final stored = op.confirmed(list.length + 1);
    list.add(stored);
    _byId[op.id] = stored;
    return InsertResult(InsertOutcome.stored, stored.pageSeq);
  }

  /// Operations of [pageId] after [afterSeq], at most [limit].
  List<BoardOp> fetchAfter(String pageId, int afterSeq, int limit) =>
      (opsByPage[pageId] ?? const <BoardOp>[])
          .where((op) => op.pageSeq! > afterSeq)
          .take(limit)
          .toList();

  /// Closes [pageId] if it is live; returns the live page.
  String clearPage(String pageId) {
    if (pageId == livePage) _openPage();
    return livePage;
  }
}

/// One device's network link: can be offline, and loses requests or answers at the given rates.
class FakeLink implements OpServer {
  FakeLink(
    this.server, {
    Random? random,
    this.loseRequest = 0,
    this.loseAnswer = 0,
  }) : _random = random ?? Random(1);

  final FakeServer server;
  final Random _random;
  double loseRequest;
  double loseAnswer;
  bool online = true;

  /// Requests made, for cost checks.
  int requests = 0;

  /// Throws before the server sees the request when offline or when the request is lost.
  void _before() {
    requests++;
    if (!online || _random.nextDouble() < loseRequest) {
      throw const OfflineException('request lost');
    }
  }

  /// Throws after the server acted when the answer is lost.
  void _after() {
    if (_random.nextDouble() < loseAnswer) {
      throw const OfflineException('answer lost');
    }
  }

  @override
  Future<InsertResult> insert(String boardId, BoardOp op) async {
    _before();
    final result = server.insert(op);
    _after();
    return result;
  }

  @override
  Future<List<BoardOp>> fetchAfter(
    String pageId,
    int afterSeq, {
    int limit = 1000,
  }) async {
    _before();
    final result = server.fetchAfter(pageId, afterSeq, limit);
    _after();
    return result;
  }

  @override
  Future<String> livePage(String boardId) async {
    _before();
    final result = server.livePage;
    _after();
    return result;
  }

  @override
  Future<String> clearPage(String boardId, String pageId) async {
    _before();
    final result = server.clearPage(pageId);
    _after();
    return result;
  }
}

/// An outbox kept in memory, as a file would keep it across an app kill.
class MemoryOutbox implements OutboxStore {
  final Map<String, Map<String, Object?>> _saved =
      <String, Map<String, Object?>>{};

  @override
  Future<void> save(String boardId, OutboxState state) async {
    _saved[boardId] = <String, Object?>{
      'page': state.pageId,
      'pending': <Map<String, Object?>>[
        for (final op in state.pending) op.toLocalJson(),
      ],
    };
  }

  @override
  Future<OutboxState> load(String boardId) async {
    final saved = _saved[boardId];
    if (saved == null) return const OutboxState(null, <BoardOp>[]);
    return OutboxState(saved['page'] as String?, <BoardOp>[
      for (final row in saved['pending']! as List<Map<String, Object?>>)
        BoardOp.fromRow(row),
    ]);
  }
}
