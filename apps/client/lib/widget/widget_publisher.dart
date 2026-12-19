// Sends a new widget image of the open board after a drawing pause or when the app goes to the background.
// Owns the pause timer, what one image stands for (page and page_seq), painting it while the app is in front,
// and the retry after the server's throttle (decision 0015). Used by app.dart, one publisher per open synced board.
//
// Android does not finish painting an image while the app is in the background (Ben's phone, 2026-12-19:
// after Home nothing was sent). So the image is painted soon after each stored change while the app is in
// front, kept, and only uploaded later (after the pause, or at once when the app goes to the background).

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../sync/page_state.dart';
import '../sync/sync_engine.dart';
import 'board_image.dart';
import 'widget_host.dart';
import 'widget_server.dart';

/// Paints a page's items into a PNG; [paintBoardPng] in the app, a fake in tests.
typedef BoardPainter = Future<Uint8List> Function(
  List<PageItem> items, {
  Map<String, ui.Image> photos,
});

/// One painted widget image and the moment of the board it stands for.
class _Painted {
  const _Painted(this.pageId, this.number, this.seq, this.png);

  final String pageId;
  final int number;
  final int seq;
  final Uint8List png;

  String get key => '$pageId:$seq';
}

/// Watches my own changes on one board and publishes the board's widget image after a pause.
class WidgetPublisher {
  WidgetPublisher({
    required this.engine,
    required this.server,
    required this.host,
    Map<String, ui.Image> Function()? photos,
    String? Function()? deviceId,
    BoardPainter? painter,
    this.pause = const Duration(seconds: 20),
    this.paintDelay = const Duration(seconds: 2),
    this.paintTimeout = const Duration(seconds: 10),
    this.errorWait = const Duration(minutes: 1),
  }) : _photos = photos ?? (() => const <String, ui.Image>{}),
       _deviceId = deviceId ?? (() => null),
       _painter = painter ?? _defaultPainter;

  final SyncEngine engine;
  final WidgetServer server;
  final WidgetHost host;

  /// Quiet time after my last change before the image is sent (widget rule 1).
  final Duration pause;

  /// Quiet time after my last change before the image is painted (while the app is in front).
  final Duration paintDelay;

  /// Longest wait for one painting; a stuck painting must never block the publisher.
  final Duration paintTimeout;

  /// Wait after a failed try (offline, server error) before the next one.
  final Duration errorWait;

  final Map<String, ui.Image> Function() _photos;
  final String? Function() _deviceId;
  final BoardPainter _painter;
  final Map<String, int> _pageNumbers = <String, int>{};

  Timer? _sendTimer;
  Timer? _paintTimer;
  bool _dirty = false;
  bool _busy = false;
  bool _closed = false;
  bool _inFront = true;
  int _changes = 0;

  /// The newest painted image (it may be older than the board when the app went away meanwhile).
  _Painted? _painted;

  /// The (page, seq) whose image the server pushed or found older: nothing more to send for it.
  String? _doneKey;

  static Future<Uint8List> _defaultPainter(
    List<PageItem> items, {
    Map<String, ui.Image> photos = const <String, ui.Image>{},
  }) => paintBoardPng(items, photos: photos);

  /// True while a change of mine has not reached the widgets yet.
  bool get dirty => _dirty;

  /// Starts watching my changes on [engine].
  void start() {
    engine.onLocalChange = _onLocalChange;
  }

  /// Stops watching; a waiting image is dropped (the next open publishes again after a change).
  void dispose() {
    _closed = true;
    _sendTimer?.cancel();
    _paintTimer?.cancel();
    if (engine.onLocalChange == _onLocalChange) engine.onLocalChange = null;
  }

  /// The app came to the front or went away. Painting happens only in front; back in front, a change
  /// that could not be painted is painted and sent after the usual pause.
  void setInFront(bool inFront) {
    _inFront = inFront;
    if (inFront && _dirty) {
      _schedulePaint(paintDelay);
      _scheduleSend(pause);
    }
  }

  /// The app goes to the background: send the newest painted image now (widget rule 1).
  Future<void> flush() async {
    if (_dirty) await publishNow();
  }

  void _onLocalChange() {
    _dirty = true;
    _changes++;
    _schedulePaint(paintDelay);
    _scheduleSend(pause);
  }

  void _scheduleSend(Duration wait) {
    if (_closed) return;
    _sendTimer?.cancel();
    _sendTimer = Timer(wait, () => unawaited(publishNow()));
  }

  void _schedulePaint(Duration wait) {
    if (_closed) return;
    _paintTimer?.cancel();
    _paintTimer = Timer(wait, () => unawaited(_paintNow()));
  }

  /// The key of the board as stored now, or null while my changes are not stored yet.
  String? get _storedKey {
    final pageId = engine.pageId;
    if (pageId == null || engine.pending.isNotEmpty) return null;
    return '$pageId:${engine.lastSeq}';
  }

  /// Paints the stored page if it is not painted yet. Only in front; waits while changes are unsent.
  Future<_Painted?> _paintNow() async {
    if (_closed || !_inFront) return _painted;
    final key = _storedKey;
    if (key == null) {
      // The image must stand for a stored page_seq; look again soon.
      _schedulePaint(const Duration(seconds: 1));
      return _painted;
    }
    if (_painted?.key == key) return _painted;
    final pageId = engine.pageId!;
    final seq = engine.lastSeq;
    final items = PageState.visible(engine.confirmed, base: engine.base);
    final number = _pageNumbers[pageId] ??= await server.pageNumber(pageId);
    final png = await _painter(items, photos: _photos()).timeout(paintTimeout);
    final painted = _Painted(pageId, number, seq, png);
    // A newer painting may have finished meanwhile; never go back.
    if (_painted == null || _painted!.pageId != pageId || _painted!.seq < seq) {
      _painted = painted;
      // My own widgets do not wait for the server (decision 0015, step 7).
      unawaited(host.showImage(engine.boardId, number, seq, png));
    }
    return _painted;
  }

  /// Sends the newest painted image (painting it first when in front). Returns true when the widgets
  /// show the board as stored now (pushed, or a newer image was already there).
  Future<bool> publishNow() async {
    if (_closed || _busy) return false;
    _busy = true;
    _sendTimer?.cancel();
    final changesAtStart = _changes;
    try {
      final image = await _paintNow();
      if (image == null) {
        _scheduleSend(pause);
        return false;
      }
      final sent = await _send(image);
      final current = sent && image.key == _storedKey;
      if (current && _changes == changesAtStart) _dirty = false;
      // Sent an older painting (from the background): the rest goes out once the app is back in front.
      if (sent && !current && _inFront) _scheduleSend(pause);
      return current;
    } on Object catch (e) {
      debugPrint('widget image failed: $e');
      // The server says this board will never take my image (left, view only, page closed): stop trying
      // until my next change (review Minor 3). Anything else (offline, server error) is tried again.
      if (!_neverAccepted('$e')) _scheduleSend(errorWait);
      return false;
    } finally {
      _busy = false;
    }
  }

  /// True for server answers that do not change by trying again.
  static bool _neverAccepted(String error) => const <String>[
    'not_member',
    'board_view_only',
    'page_closed',
    'bad_path',
  ].any(error.contains);

  /// Uploads and reports one painted image. True when the server pushed it or had a newer one.
  Future<bool> _send(_Painted image) async {
    if (image.key == _doneKey) return true;
    final path = '${engine.boardId}/widget/${image.number}-${image.seq}.png';
    await server.upload(path, image.png);
    final answer = await server.report(
      boardId: engine.boardId,
      pageId: image.pageId,
      pageSeq: image.seq,
      path: path,
      deviceId: _deviceId(),
    );
    if (answer.pushed ||
        answer.status == 'older' ||
        answer.retryAfter == null) {
      _doneKey = image.key;
      return true;
    }
    // The server keeps the image but pushes at most every 15 s per board: report it again then.
    _scheduleSend(Duration(seconds: answer.retryAfter!));
    return false;
  }
}
