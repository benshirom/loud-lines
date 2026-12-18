// The board's sync engine: draw locally first, keep unsent operations in an outbox, send them in
// order, and fetch other people's operations by page_seq (sync rules 2, 3, 7; decision 0011).
// Owns the confirmed and pending operations of the live page and the page switch after a clear.
// Used by the board model with the Supabase server, and by the SYNC-2 and SYNC-3 tests with fakes.

import 'dart:async';
import 'dart:math';

import 'board_op.dart';
import 'page_state.dart';

/// The server could not be reached (or the answer was lost). Unsent operations stay in the outbox.
class OfflineException implements Exception {
  const OfflineException([this.message = 'offline']);

  final String message;

  @override
  String toString() => 'OfflineException: $message';
}

/// The answer to one insert.
enum InsertOutcome {
  /// Stored now.
  stored,

  /// Stored earlier (the same id was sent before and the answer was lost).
  duplicate,

  /// The page was cleared: nothing more can be added to it.
  pageClosed,

  /// Refused for good by a rule (view-only board, not a member, undo of another person's line).
  /// Never used for an unknown error: that counts as offline, so the line stays in the outbox.
  refused,
}

/// The outcome of one insert, with the page_seq the server gave when it was stored now.
class InsertResult {
  const InsertResult(this.outcome, [this.pageSeq]);

  final InsertOutcome outcome;
  final int? pageSeq;
}

/// What the engine needs from the server. Every call may throw [OfflineException].
abstract class OpServer {
  /// Stores one operation.
  Future<InsertResult> insert(String boardId, BoardOp op);

  /// Operations of [pageId] with page_seq above [afterSeq], in page_seq order, at most [limit].
  Future<List<BoardOp>> fetchAfter(String pageId, int afterSeq, {int limit});

  /// The board's live page id.
  Future<String> livePage(String boardId);

  /// Closes [pageId] if it is still live and returns the live page afterwards.
  Future<String> clearPage(String boardId, String pageId);
}

/// What the device keeps between app starts: the last known live page and the unsent operations.
class OutboxState {
  const OutboxState(this.pageId, this.pending);

  /// The live page when last seen, so drawing works when the app starts offline (sync rule 3).
  final String? pageId;

  /// Operations not yet confirmed, oldest first.
  final List<BoardOp> pending;
}

/// Where the outbox lives between app starts (a file in the app; memory in tests).
abstract class OutboxStore {
  /// Saves the state; called before anything is sent.
  Future<void> save(String boardId, OutboxState state);

  /// The state saved last time (no page and nothing pending the first time).
  Future<OutboxState> load(String boardId);
}

/// Makes random v4 UUIDs for operation ids, from a secure random source unless one is given.
class IdMaker {
  IdMaker([Random? random]) : _random = random ?? Random.secure();

  final Random _random;

  /// A new random id.
  String next() {
    final b = List<int>.generate(16, (_) => _random.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final hex = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-${hex.substring(20)}';
  }
}

/// The sync engine of one board.
class SyncEngine {
  SyncEngine({
    required this.boardId,
    required this.me,
    required this.server,
    required this.store,
    IdMaker? ids,
    this.fetchLimit = 1000,
  }) : ids = ids ?? IdMaker();

  final String boardId;
  final String me;
  final OpServer server;
  final OutboxStore store;
  final IdMaker ids;

  /// Rows per fetch (the server's maximum is 1000).
  final int fetchLimit;

  /// Called after anything visible changed.
  void Function()? onChange;

  /// Called after a page was cleared (by me or by someone else).
  void Function(String newPageId)? onPageChange;

  /// Called when the server refused one of my operations for good (for example a view-only board).
  void Function(BoardOp op)? onRefused;

  /// Called after one of my operations was stored with [seq], so others can be told (live channel).
  void Function(String pageId, int seq)? onStored;

  String? _pageId;
  final List<BoardOp> _confirmed = <BoardOp>[];
  final Set<String> _confirmedIds = <String>{};
  final List<BoardOp> _pending = <BoardOp>[];
  int _lastSeq = 0;
  Future<void> _queue = Future<void>.value();
  Future<void> _saving = Future<void>.value();

  /// My actions on this page from this device, newest last, for undo (decision 0011: at most 50).
  final List<String> _history = <String>[];
  static const int undoDepth = 50;

  /// The live page, or null before [open] finished.
  String? get pageId => _pageId;

  /// Highest page_seq held (all numbers up to it are held, with no gaps).
  int get lastSeq => _lastSeq;

  /// Operations not yet confirmed by the server, oldest first.
  List<BoardOp> get pending => List<BoardOp>.unmodifiable(_pending);

  /// Numbered operations of the live page, in page_seq order.
  List<BoardOp> get confirmed => List<BoardOp>.unmodifiable(_confirmed);

  /// All operations of the live page: numbered first, then pending in the order made.
  List<BoardOp> get all => <BoardOp>[..._confirmed, ..._pending];

  /// What is on the page now.
  List<PageItem> get visible => PageState.visible(all);

  /// Loads the outbox, finds the live page, sends what is waiting and catches up.
  /// Without a network it still shows the outbox, and [resume] finishes the job later.
  Future<void> open() => _serial(() async {
    final saved = await store.load(boardId);
    _pending
      ..clear()
      ..addAll(saved.pending);
    _pageId = saved.pageId ?? (_pending.isEmpty ? null : _pending.first.pageId);
    onChange?.call();
    await _syncNow();
  });

  /// Tries again after a network loss: page check, send, catch up.
  Future<void> resume() => _serial(_syncNow);

  /// Someone told us (over the live channel) that [pageId] has an operation numbered [seq].
  Future<void> hint(String pageId, int seq) => _serial(() async {
    if (pageId != _pageId) {
      await _syncNow(); // a clear happened: _syncNow finds the new live page
    } else if (seq > _lastSeq) {
      try {
        await _catchUp();
      } on OfflineException {
        // Caught up on resume().
      }
    }
  });

  /// Adds my new operation: shown at once, saved in the outbox, then sent (later, when offline).
  /// The save starts now, not after earlier sends: a slow network must never leave a line only in
  /// memory, where a killed app would lose it (reviewer, Phase 4).
  Future<void> add(BoardOp op) {
    _pending.add(op);
    if (op.kind != OpKind.undo) {
      _history.add(op.id);
      if (_history.length > undoDepth) _history.removeAt(0);
    }
    onChange?.call();
    final saved = _save();
    return _serial(() async {
      await saved;
      try {
        await _sendAll();
      } on OfflineException {
        // Saved in the outbox; sent on resume().
      }
    });
  }

  /// A stroke of mine on the live page.
  /// [id] is given when the line already went out live under that id (live_session.dart).
  BoardOp newStroke({
    required String style,
    required int color,
    required List<OpPoint> points,
    String? id,
  }) => BoardOp.stroke(
    id: id ?? ids.next(),
    pageId: _requirePage(),
    authorId: me,
    style: style,
    color: color,
    points: points,
  );

  /// An erase of mine on the live page.
  BoardOp newErase({
    required List<String> removed,
    List<ErasePiece> pieces = const <ErasePiece>[],
  }) => BoardOp.erase(
    id: ids.next(),
    pageId: _requirePage(),
    authorId: me,
    removed: removed,
    pieces: pieces,
  );

  /// The operation [undo] would take back now, or null (the app greys out the undo button).
  String? get undoTarget {
    final present = <String>{for (final op in all) op.id};
    final undone = PageState.undoneIds(all);
    for (final id in _history.reversed) {
      if (present.contains(id) && !undone.contains(id)) return id;
    }
    return null;
  }

  /// Takes back my newest action on this page from this device that is not undone yet
  /// (at most [undoDepth] back). Returns false when there is none.
  Future<bool> undo() async {
    final target = undoTarget;
    if (target == null) return false;
    _history.removeRange(_history.lastIndexOf(target), _history.length);
    await add(
      BoardOp.undo(
        id: ids.next(),
        pageId: _requirePage(),
        authorId: me,
        target: target,
      ),
    );
    return true;
  }

  /// Clears the board: the live page becomes history and a new page opens (CLEAR-1).
  /// Throws [OfflineException] without a network: a clear is not queued.
  Future<void> clear() => _serial(() async {
    await _sendAll();
    final next = await server.clearPage(boardId, _requirePage());
    await _switchPage(next);
    await _sendAll();
  });

  String _requirePage() =>
      _pageId ?? (throw StateError('the board is not open yet'));

  /// Saves the current page and outbox. Saves run one after another, each with the state at the
  /// moment it runs, so the file always ends with the newest state.
  Future<void> _save() {
    final next = _saving.then(
      (_) =>
          store.save(boardId, OutboxState(_pageId, List<BoardOp>.of(_pending))),
    );
    _saving = next.catchError((Object _) {});
    return next;
  }

  /// Runs [task] after the tasks before it, so sends and fetches never overlap.
  Future<void> _serial(Future<void> Function() task) {
    final next = _queue.then((_) => task());
    _queue = next.catchError((Object _) {});
    return next;
  }

  /// Page check, send, catch up. Offline is not an error here: it is tried again on [resume].
  Future<void> _syncNow() async {
    try {
      final live = await server.livePage(boardId);
      if (live != _pageId) await _switchPage(live);
      await _sendAll();
      await _catchUp();
    } on OfflineException {
      // Stay with what we have; the outbox is saved.
    }
  }

  /// Sends the outbox in order. Stops at the first network loss.
  Future<void> _sendAll() async {
    var i = 0;
    while (i < _pending.length) {
      final op = _pending[i];
      if (op.pageId != _pageId) {
        await _switchPage(
          _pageId!,
        ); // re-home ops of an old page (see _switchPage)
        continue;
      }
      final result = await server.insert(boardId, op);
      if (result.outcome == InsertOutcome.stored) {
        onStored?.call(op.pageId, result.pageSeq!);
      }
      switch (result.outcome) {
        case InsertOutcome.stored when result.pageSeq == _lastSeq + 1:
          // Next in line: confirm it now, no fetch needed (drawing alone costs one request per line).
          _pending.removeAt(i);
          _confirm(op.confirmed(result.pageSeq!));
          await _save();
          onChange?.call();
        case InsertOutcome.stored:
        case InsertOutcome.duplicate:
          i++; // someone else's operation came first: catch-up brings this one back with its page_seq
        case InsertOutcome.pageClosed:
          await _switchPage(await server.livePage(boardId));
          i = 0;
        case InsertOutcome.refused:
          _pending.removeAt(i);
          await _save();
          onRefused?.call(op);
          onChange?.call();
      }
    }
    await _catchUp();
  }

  /// Fetches everything after [lastSeq] on the live page, in pages of [fetchLimit].
  Future<void> _catchUp() async {
    final page = _pageId;
    if (page == null) return;
    var changed = false;
    var more = true;
    while (more) {
      final batch = await server.fetchAfter(page, _lastSeq, limit: fetchLimit);
      more = batch.length == fetchLimit;
      for (final op in batch) {
        if (op.pageSeq != _lastSeq + 1) {
          more = false; // a gap (should not happen: page_seq commits in order); ask again next time
          break;
        }
        _confirm(op);
        _pending.removeWhere((p) => p.id == op.id);
        changed = true;
      }
    }
    if (changed) {
      await _save();
      onChange?.call();
    }
  }

  /// Ids of the operations on [page] after [afterSeq].
  Future<Set<String>> _idsOn(String page, int afterSeq) async {
    final ids = <String>{};
    var after = afterSeq;
    while (true) {
      final batch = await server.fetchAfter(page, after, limit: fetchLimit);
      // Ask until an empty answer: the server may cap rows below fetchLimit, and a missed id here
      // would send a line again on the new page (reviewer, Phase 4).
      if (batch.isEmpty) return ids;
      ids.addAll(batch.map((op) => op.id));
      after = batch.last.pageSeq!;
    }
  }

  /// Adds a numbered operation that follows [lastSeq] directly.
  void _confirm(BoardOp op) {
    _lastSeq = op.pageSeq!;
    if (_confirmedIds.add(op.id)) _confirmed.add(op);
  }

  /// Moves to [newPage]. What my unsent work on an old page shows (my lines, texts and photos as
  /// my own unsent erases and undos left them) is sent again on the new page with new ids; the
  /// erases and undos themselves are not, because they refer to a page that is now history
  /// (decision 0011). So nothing I drew is lost, and a line I undid does not come back.
  /// First it asks each old page which operations arrived there after all (an answer may have been
  /// lost), so a line is never both in history and on the new page. Throws [OfflineException]
  /// before changing anything when that check cannot be made.
  Future<void> _switchPage(String newPage) async {
    final oldPage = _pageId;
    final oldPages = <String>{
      for (final op in _pending)
        if (op.pageId != newPage) op.pageId,
    };
    final landed = <String>{};
    for (final page in oldPages) {
      landed.addAll(await _idsOn(page, page == oldPage ? _lastSeq : 0));
    }
    _pending.removeWhere((op) => landed.contains(op.id));

    final moved = <BoardOp>[];
    for (final page in oldPages) {
      final unsent = <BoardOp>[
        for (final op in _pending)
          if (op.pageId == page) op,
      ];
      final unsentAdds = <String>{
        for (final op in unsent)
          if (op.kind != OpKind.erase && op.kind != OpKind.undo) op.id,
      };
      final shown = PageState.visible(<BoardOp>[
        if (page == oldPage) ..._confirmed,
        ...unsent,
      ]);
      for (final item in shown) {
        if (!unsentAdds.contains(item.sourceId)) continue;
        moved.add(
          BoardOp(
            id: ids.next(),
            pageId: newPage,
            authorId: item.authorId,
            kind: item.kind,
            payload: item.kind == OpKind.stroke
                ? <String, Object?>{
                    ...item.payload,
                    'points': <List<num>>[
                      for (final p in item.points) p.toJson(),
                    ],
                  }
                : item.payload,
          ),
        );
      }
    }
    moved.addAll(_pending.where((op) => op.pageId == newPage));

    _pageId = newPage;
    if (oldPage != newPage) {
      _confirmed.clear();
      _confirmedIds.clear();
      _lastSeq = 0;
      _history.clear();
    }
    _pending
      ..clear()
      ..addAll(moved);
    await _save();
    if (oldPage != null && oldPage != newPage) onPageChange?.call(newPage);
    onChange?.call();
  }
}
