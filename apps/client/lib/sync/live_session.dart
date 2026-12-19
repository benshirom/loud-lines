// One open board: the sync engine plus the live channel. My finger's points go out in batches while
// someone else is here; my stored lines send a short hint so others fetch them at once; friends'
// unfinished lines are kept until their stroke operation arrives through sync (decisions 0004, 0011).
// Owns the 200 ms batch timer and the wiring between engine, channel and live ink. Pure Dart.
// Used by the board model in the app and by tool/sync1_pair.dart (SYNC-1).

import 'dart:async';

import 'board_op.dart';
import 'live_channel.dart';
import 'live_points.dart';
import 'sync_engine.dart';

/// The live side of an open board.
class LiveSession {
  LiveSession({
    required this.engine,
    required this.link,
    this.batchEvery = const Duration(milliseconds: 200),
    int Function()? nowMs,
  }) : _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch);

  final SyncEngine engine;
  final LiveLink link;
  final Duration batchEvery;
  final int Function() _nowMs;

  final LiveBatcher batcher = LiveBatcher();
  final LiveInk ink = LiveInk();

  /// Called when friends' live lines or the people here changed.
  void Function()? onChange;

  /// Batches that carried a hint after my stored operations (counted for COST checks).
  int get hintsSent => batcher.hintsSent;

  Timer? _timer;
  bool _stopped = false;
  bool _joined = false;
  void Function()? _engineChangeBefore;
  int _lastOtherPageSyncMs = -1 << 40;
  StreamSubscription<LiveMessage>? _messages;
  StreamSubscription<Set<String>>? _presence;
  String? _lineId;
  String _style = 'brush';
  int _color = 0;
  final List<OpPoint> _points = <OpPoint>[];

  /// The id of the line under my finger, or null.
  String? get currentLineId => _lineId;

  /// Opens the board: sync first (works offline), then the live channel.
  /// A [stop] while this is still running wins: nothing is joined or started afterwards.
  Future<void> start() async {
    engine.onStored = _onStored;
    _engineChangeBefore = engine.onChange;
    engine.onChange = () {
      _engineChangeBefore?.call();
      _dropLanded();
    };
    final previousPage = engine.onPageChange;
    engine.onPageChange = (page) {
      previousPage?.call(page);
      ink.clear();
      onChange?.call();
    };
    await engine.open();
    if (_stopped) return;
    _messages = link.messages.listen(_onMessage);
    _presence = link.presence.listen((people) {
      ink.lines
          .map((l) => l.from)
          .toSet()
          .difference(people)
          .forEach(ink.dropFrom);
      onChange?.call();
    });
    _timer = Timer.periodic(batchEvery, (_) => _tick());
    await _join();
    // A friend's line stored after open() caught up but before the channel was joined sent its
    // hint to nobody: catch up once more now that hints arrive (reviewer, step 10).
    if (_joined && !_stopped) {
      try {
        await engine.resume();
      } on OfflineException {
        // the 15 s retry and the next hint catch up
      }
    }
  }

  /// After a network loss: sync again, and join the live channel if that failed before.
  Future<void> resume() async {
    if (_stopped) return;
    await engine.resume();
    if (!_joined) await _join();
  }

  /// True while the live channel is joined.
  bool get joined => _joined;

  /// Clears the board (needs a network) and tells the others in the next batch, so they move to
  /// the new page at once instead of on their next poll.
  Future<void> clear() async {
    await engine.clear();
    final page = engine.pageId;
    if (page != null) batcher.hint(page, 0);
  }

  /// Closes the board for good: timer, listeners, channel, and the engine callbacks it set.
  Future<void> stop() async {
    _stopped = true;
    _timer?.cancel();
    await _messages?.cancel();
    await _presence?.cancel();
    engine
      ..onStored = null
      ..onChange = _engineChangeBefore
      ..onPageChange = null;
    _joined = false;
    await link.leave();
  }

  /// Joins the live channel; without it, drawing and sync still work.
  Future<void> _join() async {
    try {
      await link.join();
      _joined = true;
    } on Object {
      _joined = false; // offline or refused; [resume] tries again
    }
    if (_stopped && _joined) {
      _joined = false;
      await link.leave(); // stop() ran while joining
    }
  }

  /// My finger went down at [point] with the chosen style and color.
  void down(OpPoint point, {required String style, required int color}) {
    _lineId = engine.ids.next();
    _style = style;
    _color = color;
    _points
      ..clear()
      ..add(point);
    batcher.down(_lineId!, style, color, point.toJson());
  }

  /// My finger moved.
  void move(OpPoint point) {
    if (_lineId == null) return;
    _points.add(point);
    batcher.move(point.toJson());
  }

  /// My finger went up: the line is stored (outbox first) with the id its live copy used.
  Future<void> up() async {
    final id = _lineId;
    if (id == null) return;
    _lineId = null;
    batcher.up();
    await engine.add(
      engine.newStroke(
        id: id,
        style: _style,
        color: _color,
        points: List<OpPoint>.of(_points),
      ),
    );
  }

  /// Sends the batch of the last 200 ms, if anyone else is here.
  void _tick() {
    final batch = batcher.tick(othersHere: link.othersHere);
    if (batch != null) link.send('pts', batch);
    final before = ink.lines.length;
    ink.dropStale(_nowMs());
    if (ink.lines.length != before) onChange?.call();
  }

  /// One of my operations was stored: the next batch tells the others to fetch it now. It costs no
  /// message of its own and goes out only if anyone is here (rule 6, COST-1).
  void _onStored(String pageId, int seq) => batcher.hint(pageId, seq);

  /// A friend's batch: live points for the ink, and maybe a hint to fetch a stored operation.
  void _onMessage(LiveMessage message) {
    if (message.event != 'pts') return;
    final batch = ink.receive(message.from, message.payload, _nowMs());
    if (batch == null) return; // broken batch: ignored whole
    onChange?.call();
    final page = batch.hintPage;
    final seq = batch.hintSeq;
    if (page == null || seq == null) return;
    if (page != engine.pageId) {
      // Another page means a clear happened, which costs a full sync: at most one per 2 s, so a
      // member who sends made-up pages cannot keep every device busy (reviewer, Phase 4).
      final now = _nowMs();
      if (now - _lastOtherPageSyncMs < 2000) return;
      _lastOtherPageSyncMs = now;
    }
    unawaited(engine.hint(page, seq));
  }

  /// Friends' live lines whose stroke operation has arrived are no longer needed.
  void _dropLanded() {
    final known = <String>{for (final op in engine.all) op.id};
    final before = ink.lines.length;
    for (final line in ink.lines.toList()) {
      if (known.contains(line.id)) ink.landed(line.id);
    }
    if (ink.lines.length != before) onChange?.call();
  }
}
