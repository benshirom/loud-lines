// Sends a new widget image of the open board after a drawing pause or when the app goes to the background.
// Owns the pause timer, what one image stands for (page and page_seq) and the retry after the server's
// throttle (decision 0015). Used by app.dart, one publisher per open synced board.

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../sync/page_state.dart';
import '../sync/sync_engine.dart';
import 'board_image.dart';
import 'widget_host.dart';
import 'widget_server.dart';

/// Watches my own changes on one board and publishes the board's widget image after a pause.
class WidgetPublisher {
  WidgetPublisher({
    required this.engine,
    required this.server,
    required this.host,
    Map<String, ui.Image> Function()? photos,
    String? Function()? deviceId,
    this.pause = const Duration(seconds: 20),
    this.errorWait = const Duration(minutes: 1),
  }) : _photos = photos ?? (() => const <String, ui.Image>{}),
       _deviceId = deviceId ?? (() => null);

  final SyncEngine engine;
  final WidgetServer server;
  final WidgetHost host;

  /// Quiet time after my last change before an image is made (widget rule 1).
  final Duration pause;

  /// Wait after a failed try (offline, server error) before the next one.
  final Duration errorWait;

  final Map<String, ui.Image> Function() _photos;
  final String? Function() _deviceId;
  final Map<String, int> _pageNumbers = <String, int>{};

  Timer? _timer;
  bool _dirty = false;
  bool _busy = false;
  bool _closed = false;
  int _changes = 0;

  /// The (page, seq) whose image the server pushed or found older: nothing more to send for it.
  String? _doneKey;

  /// True while a change of mine has not reached the widgets yet.
  bool get dirty => _dirty;

  /// Starts watching my changes on [engine].
  void start() {
    engine.onLocalChange = _onLocalChange;
  }

  /// Stops watching; a waiting image is dropped (the next open publishes again after a change).
  void dispose() {
    _closed = true;
    _timer?.cancel();
    if (engine.onLocalChange == _onLocalChange) engine.onLocalChange = null;
  }

  /// The app goes to the background: publish now instead of after the pause (widget rule 1).
  Future<void> flush() async {
    if (_dirty) await publishNow();
  }

  void _onLocalChange() {
    _dirty = true;
    _changes++;
    _schedule(pause);
  }

  void _schedule(Duration wait) {
    if (_closed) return;
    _timer?.cancel();
    _timer = Timer(wait, () => unawaited(publishNow()));
  }

  /// Makes, uploads and reports the image of the confirmed page. Returns true when the widgets are
  /// up to date (pushed, or a newer image was already there). Unsent changes wait for another pause.
  Future<bool> publishNow() async {
    if (_closed || _busy) return false;
    final pageId = engine.pageId;
    if (pageId == null || engine.pending.isNotEmpty) {
      // The image must stand for a stored page_seq; my lines are not stored yet.
      _schedule(pause);
      return false;
    }
    _busy = true;
    _timer?.cancel();
    final changesAtStart = _changes;
    try {
      final done = await _publish(pageId, engine.lastSeq);
      if (done && _changes == changesAtStart) _dirty = false;
      return done;
    } on Object catch (e) {
      debugPrint('widget image failed: $e');
      _schedule(errorWait);
      return false;
    } finally {
      _busy = false;
    }
  }

  Future<bool> _publish(String pageId, int seq) async {
    final key = '$pageId:$seq';
    if (key == _doneKey) return true;
    final number = _pageNumbers[pageId] ??= await server.pageNumber(pageId);
    final items = PageState.visible(engine.confirmed, base: engine.base);
    final png = await paintBoardPng(items, photos: _photos());
    // My own widgets do not wait for the server (decision 0015, step 7).
    unawaited(host.showImage(engine.boardId, number, seq, png));
    final path = '${engine.boardId}/widget/$number-$seq.png';
    await server.upload(path, png);
    final answer = await server.report(
      boardId: engine.boardId,
      pageId: pageId,
      pageSeq: seq,
      path: path,
      deviceId: _deviceId(),
    );
    if (answer.pushed ||
        answer.status == 'older' ||
        answer.retryAfter == null) {
      _doneKey = key;
      return true;
    }
    // The server keeps the image but pushes at most every 15 s per board: report it again then.
    _schedule(Duration(seconds: answer.retryAfter!));
    return false;
  }
}
