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

  /// Hints sent after my stored operations (counted for COST checks).
  int hintsSent = 0;

  Timer? _timer;
  StreamSubscription<LiveMessage>? _messages;
  StreamSubscription<Set<String>>? _presence;
  String? _lineId;
  String _style = 'brush';
  int _color = 0;
  final List<OpPoint> _points = <OpPoint>[];

  /// The id of the line under my finger, or null.
  String? get currentLineId => _lineId;

  /// Opens the board: sync first (works offline), then the live channel.
  Future<void> start() async {
    engine.onStored = _onStored;
    final previousChange = engine.onChange;
    engine.onChange = () {
      previousChange?.call();
      _dropLanded();
    };
    await engine.open();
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
    try {
      await link.join();
    } on Object {
      // No live channel (offline or refused): drawing and sync still work; resume() tries again.
    }
  }

  /// Closes the board.
  Future<void> stop() async {
    _timer?.cancel();
    await _messages?.cancel();
    await _presence?.cancel();
    await link.leave();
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
    ink.dropStale(_nowMs());
  }

  /// One of my operations was stored: tell the others so they fetch it now (only if anyone is here).
  void _onStored(String pageId, int seq) {
    if (!link.othersHere) return;
    hintsSent++;
    link.send('op', <String, Object?>{'page': pageId, 'seq': seq});
  }

  void _onMessage(LiveMessage message) {
    switch (message.event) {
      case 'pts':
        ink.receive(message.from, message.payload, _nowMs());
        onChange?.call();
      case 'op':
        final page = message.payload['page'];
        final seq = message.payload['seq'];
        if (page is String && seq is num) {
          unawaited(engine.hint(page, seq.toInt()));
        }
    }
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
