// Board state for the screen: my lines, friends' lines, pen choice, erase and undo. Two modes:
// the demo (a fake friend plays in; screenshots and widget tests) and synced, on a LiveSession
// (the sync engine plus the live channel; decision 0012). Owns what the screen paints.
// Used by board_view.dart, board_screen.dart and app.dart.

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../design/tokens.dart';
import '../line/ink_stroke.dart';
import '../line/line_style.dart';
import '../sync/board_op.dart';
import '../sync/live_points.dart';
import '../sync/live_session.dart';
import '../sync/page_state.dart';
import '../sync/photo_store.dart';
import '../sync/sync_engine.dart';
import 'board_extra.dart';

/// The board's shape: 1 board width wide and this many board widths tall.
/// Every point on the board has 0 <= x <= 1 and 0 <= y <= boardHeight.
const double boardHeight = 1.6;

/// A person on the board, with the line personality they draw with.
class Person {
  const Person({required this.id, required this.style});

  final String id;
  final LineStyle style;
}

/// How a clear ended: done, no network, or refused (for example a view-only board).
enum ClearResult { done, offline, refused }

/// How adding a photo ended: done, no network (the upload needs one), or refused.
enum PhotoResult { done, offline, refused }

/// What the local person is holding: a pen, an eraser that takes a whole line,
/// or an eraser that takes only the part of a line it passes over.
enum Tool { pen, eraseLine, erasePart }

/// One thing I did that undo can take back: lines that appeared and lines that
/// went away. Drawing adds one line; one erase gesture may remove some lines and
/// add the pieces that are left of them.
class _Action {
  final List<InkStroke> added = <InkStroke>[];
  final List<InkStroke> removed = <InkStroke>[];

  /// Texts and photos that appeared or went away (demo only).
  final List<BoardExtra> addedExtras = <BoardExtra>[];
  final List<BoardExtra> removedExtras = <BoardExtra>[];

  bool get isEmpty =>
      added.isEmpty &&
      removed.isEmpty &&
      addedExtras.isEmpty &&
      removedExtras.isEmpty;

  /// Records that [line] went away. A piece made earlier in the same gesture
  /// is simply forgotten, so undo does not bring back half-erased pieces.
  void remove(InkStroke line) {
    if (!added.remove(line)) removed.add(line);
  }
}

/// The line of a stroke item, in its own style and color. Also used for the widget image.
InkStroke strokeFromItem(PageItem item) {
  final color = item.color;
  final style = LineStyles.fromKey(item.style);
  final line = InkStroke(
    id: item.id,
    style: color == null ? style : style.withColor(Color(color)),
    author: item.authorId ?? '',
  );
  for (final p in item.points) {
    line.add(InkPoint(p.x, p.y, p.ms, p.pressure));
  }
  return line;
}

/// Board state: finished lines, the line under my finger, and the friend's arriving line.
class BoardModel extends ChangeNotifier {
  /// A board; with [withFakeFriend] the friend's demo lines wait to play in. With [waitForBoard]
  /// nothing can be drawn until [attach] (a synced board that is still opening).
  BoardModel({bool withFakeFriend = true, bool waitForBoard = false})
    : _waiting = waitForBoard {
    if (withFakeFriend) _friendScript.addAll(fakeFriendLines());
  }

  /// A read-only board that shows [items] (a page from history). Nothing can be drawn on it.
  BoardModel.page(List<PageItem> items, {PhotoStore? photos})
    : _waiting = false,
      _readOnly = true {
    _photos = photos;
    _showItems(items);
  }

  /// Me: the first to join, so I get the brush.
  static const Person me = Person(id: 'me', style: LineStyles.brush);

  /// The fake friend: second to join, so they get the fine liner.
  static const Person friend = Person(
    id: 'friend',
    style: LineStyles.fineLiner,
  );

  /// The pens I can pick. A pen sets only the color; the line style is picked apart.
  static const List<Color> penColors = <Color>[Ink.red, Ink.blue, Ink.black];

  final List<InkStroke> _finished = <InkStroke>[];
  final List<InkStroke> _friendScript = <InkStroke>[];
  final List<_Action> _history = <_Action>[];

  /// The line under my finger, or null.
  InkStroke? live;

  /// The friend's line playing in now, and how far it is, in ms.
  InkStroke? arriving;
  int arrivingMs = 0;

  /// How long the "is drawing" tag still stays after the friend's last line landed.
  int tagHoldMs = 0;

  Color penColor = Ink.red;
  Tool tool = Tool.pen;

  /// My line style, picked apart from the color (Ben, 2026-12-18). It is my
  /// recognizable line: every color I draw with keeps it. Starts as the brush.
  LineStyle myStyle = BoardModel.me.style;

  DateTime? _liveStart;
  Offset? _lastErase;
  _Action? _erasing;

  // Synced mode (null in the demo).
  LiveSession? _session;
  Timer? _retry;
  final Map<String, InkStroke> _itemCache = <String, InkStroke>{};
  List<InkStroke> _friendsLive = <InkStroke>[];
  final Map<String, InkStroke> _liveCache = <String, InkStroke>{};

  /// During an erase gesture in synced mode: each new piece and the visible item it came from,
  /// and the visible items the gesture removed. Sent as one erase operation at finger up.
  final Map<String, String> _pieceOrigin = <String, String>{};
  final Set<String> _gestureRemoved = <String>{};
  bool _engineChangedDuringGesture = false;

  /// The board's name from the server, or null in the demo.
  String? boardTitle;

  /// True while a synced board is not open yet (drawing is off then).
  bool _waiting;

  /// True for a page from history: it only shows what was there.
  bool _readOnly = false;

  /// True when the owner's plan does not cover this board: members read it, nobody adds (PLAN-2).
  bool _viewOnly = false;
  bool get viewOnly => _viewOnly;
  set viewOnly(bool value) {
    if (value == _viewOnly) return;
    _viewOnly = value;
    if (value && live != null) live = null;
    notifyListeners();
  }

  /// True for a page from history.
  bool get readOnly => _readOnly;

  /// Texts and photos, in drawing order. The painter puts photos under the lines and texts over
  /// them, so a photo never hides a line and a text is always readable (decision 0013).
  final List<BoardExtra> _extras = <BoardExtra>[];
  List<BoardExtra> get extras => List<BoardExtra>.unmodifiable(_extras);

  /// Decoded photos by path; a photo not here yet is painted as an empty frame.
  final Map<String, Image> photoImages = <String, Image>{};
  final Set<String> _loadingPhotos = <String>{};
  PhotoStore? _photos;
  int _demoIds = 0;

  /// Called with the new style key (brush, fineLiner, marker) when I pick another line style,
  /// so the app can save it on my profile.
  void Function(String key)? onStyleChanged;

  /// True when a finger may draw now: not waiting for the board, not view-only or history, and a
  /// synced board knows its page.
  bool get canDraw =>
      !_waiting &&
      !_readOnly &&
      !_viewOnly &&
      (_session == null || _session!.engine.pageId != null);

  /// True when undo has something to take back.
  bool get canUndo =>
      canDraw &&
      switch (_session) {
        final session? => session.engine.undoTarget != null,
        null => _history.isNotEmpty,
      };

  /// True when the board runs on the sync engine instead of the demo.
  bool get synced => _session != null;

  /// My user id in synced mode, or the demo id.
  String get meId => _session?.engine.me ?? me.id;

  /// Friends' lines that are still being drawn (synced mode), painted whole.
  List<InkStroke> get friendsLive => List<InkStroke>.unmodifiable(_friendsLive);

  /// Runs the board on [session]: opens it (sync first, then the live channel) and from then on
  /// paints what the engine and the channel say. The demo friend is stopped.
  Future<void> attach(
    LiveSession session, {
    String? title,
    PhotoStore? photos,
    bool viewOnly = false,
  }) async {
    await detach(); // never two sessions at once
    _friendScript.clear();
    arriving = null;
    _finished.clear();
    _extras.clear();
    _history.clear();
    boardTitle = title;
    _photos = photos;
    _viewOnly = viewOnly;
    _session = session;
    session.engine.onChange = _onEngineChange;
    session.engine.onRefused = _onRefused;
    session.onChange = _onLiveChange;
    notifyListeners();
    await session.start();
    if (_session != session) return; // detached while opening
    _waiting = false;
    _rebuildFromEngine();
    // Only while something waits: unsent work, or no live channel (then no hints arrive either).
    _retry = Timer.periodic(const Duration(seconds: 15), (_) {
      if (session.engine.pending.isNotEmpty || !session.joined) resume();
    });
    notifyListeners();
  }

  /// Stops the synced board (sign-out or app close) and empties the screen, so the next person
  /// never sees this board. Drawing stays off until the next [attach].
  Future<void> detach() async {
    final session = _session;
    if (session == null) return;
    _session = null;
    session.engine.onRefused = null;
    _retry?.cancel();
    _retry = null;
    _waiting = true;
    _viewOnly = false;
    _finished.clear();
    _extras.clear();
    _dropPhotos();
    _loadingPhotos.clear();
    _photos = null;
    _itemCache.clear();
    _friendsLive = <InkStroke>[];
    _liveCache.clear();
    _names = const <String, String>{};
    _askedNames.clear();
    _pieceOrigin.clear();
    _gestureRemoved.clear();
    _erasing = null;
    live = null;
    boardTitle = null;
    notifyListeners();
    await session.stop();
  }

  /// After a network loss or when the app comes back: sends what waits and catches up.
  Future<void> resume() async {
    final session = _session;
    if (session == null) return;
    try {
      await session.resume();
    } on OfflineException {
      // still offline; the timer tries again
    } on Object {
      // Not a member any more, or the board is gone: the app checks the board and closes it.
      onTrouble?.call();
    }
  }

  /// How many of my operations the server refused for good on this board (view-only board, or
  /// not a member any more). The board page says so when this grows.
  int refusedCount = 0;

  /// Called when the board may have changed on the server (an operation refused, a sync that failed
  /// for another reason than the network, or a person here whose name is unknown), so the app checks
  /// the board and its members again.
  void Function()? onTrouble;

  /// The server refused one of my operations for good: it is gone from the outbox (decision 0011).
  void _onRefused(BoardOp op) {
    refusedCount++;
    notifyListeners();
    onTrouble?.call();
  }

  /// Finished lines, oldest first. Read only: change them through the methods.
  List<InkStroke> get finished => List<InkStroke>.unmodifiable(_finished);

  /// The friend's lines still waiting to play.
  bool get friendWaiting => _friendScript.isNotEmpty;

  /// True when nothing is drawn and nothing is arriving.
  bool get isEmpty =>
      _finished.isEmpty && _extras.isEmpty && live == null && arriving == null;

  /// True while a friend's line plays in, and for a short hold after it lands.
  bool get friendIsDrawing =>
      arriving != null || _friendsLive.isNotEmpty || tagHoldMs > 0;

  /// True when the friend has drawn anything here.
  bool get friendIsHere => switch (_session) {
    final session? => session.link.othersHere,
    null => friendIsDrawing || _finished.any((s) => s.author == friend.id),
  };

  /// Names of the people on this board by user id (synced mode), set by the app from the members
  /// list. A person not in it yet shows as "someone" until the next check.
  Map<String, String> _names = const <String, String>{};
  final Set<String> _askedNames = <String>{};

  /// Sets the names of the people on this board.
  void setNames(Map<String, String> names) {
    _names = Map<String, String>.unmodifiable(names);
    notifyListeners();
  }

  /// The name of [userId], or null when unknown (the screen then says "someone").
  String? nameOf(String userId) {
    final name = _names[userId];
    return name == null || name.isEmpty ? null : name;
  }

  /// The user id of the friend drawing now (synced: the newest live line), the demo friend's id,
  /// or null.
  String? get drawingFriendId {
    if (!synced) return friendIsDrawing ? friend.id : null;
    return _friendsLive.isEmpty ? null : _friendsLive.last.author;
  }

  /// User ids of the other people here now (synced), or the demo friend when it is here.
  List<String> get othersHere => switch (_session) {
    final session? => session.link.peopleHere.toList()..sort(),
    null => friendIsHere ? <String>[friend.id] : const <String>[],
  };

  /// Where the friend's pen is or last was, in board widths; null if nowhere.
  Offset? get friendTip {
    if (synced) {
      final last = _friendsLive.isEmpty ? null : _friendsLive.last;
      if (last == null || last.points.isEmpty) return null;
      return Offset(last.points.last.x, last.points.last.y);
    }
    final line = arriving;
    if (line != null) return line.tipAt(const Size(1, 1), arrivingMs);
    final last = _finished.lastWhere(
      (s) => s.author == friend.id,
      orElse: () => InkStroke(style: friend.style, author: friend.id),
    );
    return last.points.isEmpty
        ? null
        : Offset(last.points.last.x, last.points.last.y);
  }

  /// Adds a ready-made line, for demo states.
  void addFinished(InkStroke line) {
    _finished.add(line);
    notifyListeners();
  }

  /// Takes lines away with no undo step, the way a friend's erase arrives in synced mode.
  /// Used by the board benchmark (PERF-3) in the demo.
  void removeLines(Iterable<InkStroke> lines) {
    final gone = Set<InkStroke>.identity()..addAll(lines);
    final before = _finished.length;
    _finished.removeWhere(gone.contains);
    if (_finished.length != before) notifyListeners();
  }

  /// Picks a pen color and switches back to the pen.
  void pickPen(Color color) {
    penColor = color;
    tool = Tool.pen;
    notifyListeners();
  }

  /// Picks the next line style (brush, fine liner, marker, then brush again)
  /// and switches back to the pen. Lines already drawn keep their style.
  void nextStyle() {
    const all = LineStyles.all;
    final at = all.indexWhere((s) => s.name == myStyle.name);
    myStyle = all[(at + 1) % all.length];
    tool = Tool.pen;
    onStyleChanged?.call(LineStyles.keyOf(myStyle));
    notifyListeners();
  }

  /// Sets my line style from its saved key (brush, fineLiner, marker), without saving it again.
  void setStyleKey(String key) {
    myStyle = LineStyles.fromKey(key);
    notifyListeners();
  }

  /// Where the next text or photo goes: across the middle, a little lower each time, so new ones
  /// do not land exactly on top of each other.
  double _nextExtraY(double height) {
    final step = (_extras.length % 5) * 0.16;
    // A text taller than the board starts at the top (clamp needs a lower bound <= upper bound).
    return (0.3 + step).clamp(0.0, math.max(0.0, boardHeight - height));
  }

  /// Puts a text on the board in my pen color. [size] is the letter height in board widths.
  /// Returns false when nothing can be added now (still opening, view-only or history).
  bool addText(String text, double size) {
    final words = text.trim();
    if (!canDraw || words.isEmpty) return false;
    const x = 0.08;
    final probe = BoardExtra.text(
      id: '',
      author: meId,
      text: words,
      x: x,
      y: 0,
      size: size,
      color: penColor.toARGB32(),
    );
    final y = _nextExtraY(probe.box.height);
    final session = _session;
    if (session != null) {
      unawaited(
        session.engine.add(
          session.engine.newText(
            text: words,
            x: x,
            y: y,
            size: size,
            color: penColor.toARGB32(),
          ),
        ),
      );
      return true;
    }
    final item = BoardExtra.text(
      id: 'demo-text-${_demoIds++}',
      author: meId,
      text: words,
      x: x,
      y: y,
      size: size,
      color: penColor.toARGB32(),
    );
    _extras.add(item);
    _history.add(_Action()..addedExtras.add(item));
    notifyListeners();
    return true;
  }

  /// Puts a photo ([bytes], [width] x [height] pixels) on the board. In synced mode it is uploaded
  /// to the board's folder first, so it needs a network. Returns how it went.
  Future<PhotoResult> addPhoto(Uint8List bytes, int width, int height) async {
    if (!canDraw || width <= 0 || height <= 0) return PhotoResult.refused;
    // At most 0.7 board widths wide and 0.9 tall, keeping the photo's shape.
    var w = 0.7;
    var h = w * height / width;
    if (h > 0.9) {
      w = w * 0.9 / h;
      h = 0.9;
    }
    final x = (1 - w) / 2;
    final y = _nextExtraY(h);
    final session = _session;
    if (session == null) {
      final path = 'demo/${_demoIds++}.jpg';
      await _decodePhoto(path, bytes);
      final item = BoardExtra.photo(
        id: 'demo-photo-${_demoIds++}',
        author: meId,
        path: path,
        x: x,
        y: y,
        w: w,
        h: h,
      );
      _extras.add(item);
      _history.add(_Action()..addedExtras.add(item));
      notifyListeners();
      return PhotoResult.done;
    }
    final photos = _photos;
    if (photos == null) return PhotoResult.refused;
    final String path;
    try {
      path = await photos.upload(
        session.engine.boardId,
        session.engine.ids.next(),
        bytes,
      );
    } on OfflineException {
      return PhotoResult.offline;
    } on Object {
      return PhotoResult.refused;
    }
    if (_session != session || !canDraw) return PhotoResult.refused;
    await _decodePhoto(path, bytes);
    unawaited(
      session.engine.add(
        session.engine.newPhoto(path: path, x: x, y: y, w: w, h: h),
      ),
    );
    return PhotoResult.done;
  }

  /// Photos with more pixels than this are not shown (an empty frame): any member can upload a
  /// small file that claims a huge size and would use gigabytes on every device (reviewer M6).
  static const int maxPhotoPixels = 40 * 1000 * 1000;

  /// Painted photos are decoded at most this wide or tall; more is never visible on a board.
  static const int photoDecodeSide = 1600;

  /// Decodes [bytes] into [photoImages] under [path], at most [photoDecodeSide] on its long side;
  /// a broken or too large file is left out (empty frame).
  Future<void> _decodePhoto(String path, Uint8List bytes) async {
    try {
      final buffer = await ImmutableBuffer.fromUint8List(bytes);
      final descriptor = await ImageDescriptor.encoded(buffer);
      final w = descriptor.width, h = descriptor.height;
      if (w <= 0 || h <= 0 || w * h > maxPhotoPixels) {
        descriptor.dispose();
        buffer.dispose();
        return;
      }
      final wide = w >= h;
      final codec = await descriptor.instantiateCodec(
        targetWidth: wide ? math.min(w, photoDecodeSide) : null,
        targetHeight: wide ? null : math.min(h, photoDecodeSide),
      );
      final frame = await codec.getNextFrame();
      codec.dispose();
      descriptor.dispose();
      buffer.dispose();
      photoImages.remove(path)?.dispose();
      photoImages[path] = frame.image;
    } on Object {
      // not an image we can show
    }
  }

  /// Frees the decoded photos.
  void _dropPhotos() {
    for (final image in photoImages.values) {
      image.dispose();
    }
    photoImages.clear();
  }

  @override
  void dispose() {
    _dropPhotos();
    super.dispose();
  }

  /// Starts downloading photos that are on the board but not loaded yet.
  void _loadMissingPhotos() {
    final photos = _photos;
    if (photos == null) return;
    for (final extra in _extras) {
      final path = extra.path;
      if (path == null || photoImages.containsKey(path)) continue;
      if (!_loadingPhotos.add(path)) continue;
      unawaited(() async {
        try {
          final bytes = await photos.download(path);
          await _decodePhoto(path, bytes);
          if (photoImages.containsKey(path)) notifyListeners();
        } on Object {
          // offline or gone: tried again at the next change of the board
        } finally {
          _loadingPhotos.remove(path);
        }
      }());
    }
  }

  /// Switches to one of the two erasers. A line still under a finger is finished first.
  void pickEraser(Tool eraser) {
    assert(eraser != Tool.pen);
    if (live != null) up();
    tool = eraser;
    notifyListeners();
  }

  /// True while an eraser is in hand.
  bool get erasing => tool != Tool.pen;

  /// Starts a line, or an erase, at [x], [y] in board widths. [pressure] is
  /// the pen's real pressure (0 to 1), or null for a finger or mouse.
  void down(double x, double y, {double? pressure}) {
    if (!canDraw) return;
    if (erasing) {
      _lastErase = null;
      _erasing = _Action();
      _eraseTo(Offset(x, y));
      return;
    }
    _liveStart = DateTime.now();
    live = InkStroke(style: myStyle.withColor(penColor), author: meId)
      ..add(InkPoint(x, y, 0, pressure));
    _session?.down(
      OpPoint(x, y, 0, pressure),
      style: LineStyles.keyOf(myStyle),
      color: penColor.toARGB32(),
    );
    notifyListeners();
  }

  /// Adds a point to my line, or keeps erasing.
  void move(double x, double y, {double? pressure}) {
    if (erasing) {
      _eraseTo(Offset(x, y));
      return;
    }
    final line = live;
    if (line == null) return;
    final ms = DateTime.now().difference(_liveStart!).inMilliseconds;
    line.add(InkPoint(x, y, ms, pressure));
    _session?.move(OpPoint(x, y, ms, pressure));
    notifyListeners();
  }

  /// Finishes my line, or ends an erase gesture as one undo step.
  void up() {
    _lastErase = null;
    final erase = _erasing;
    _erasing = null;
    final session = _session;
    if (session != null) {
      _upSynced(session, erasing: erase != null);
      return;
    }
    if (erase != null && !erase.isEmpty) _history.add(erase);
    final line = live;
    if (line == null) return;
    _finished.add(line);
    _history.add(_Action()..added.add(line));
    live = null;
    notifyListeners();
  }

  /// Takes back my last action: removes a line I drew, or brings back lines I erased.
  void undo() {
    if (_session case final session?) {
      unawaited(session.engine.undo().catchError((Object _) => false));
      return;
    }
    if (_history.isEmpty) return;
    final action = _history.removeLast();
    _finished.removeWhere(action.added.contains);
    _finished.addAll(action.removed);
    _extras.removeWhere(action.addedExtras.contains);
    _extras.addAll(action.removedExtras);
    notifyListeners();
  }

  /// Clears the synced board: the page goes to history and a new one opens (needs a network).
  /// In the demo it simply empties the board.
  Future<ClearResult> clearBoard() async {
    final session = _session;
    if (session == null) {
      clear();
      return ClearResult.done;
    }
    try {
      await session.clear();
      return ClearResult.done;
    } on OfflineException {
      return ClearResult.offline;
    } on Object {
      return ClearResult.refused;
    }
  }

  /// Clears everything, for the "empty board" demo.
  void clear() {
    _finished.clear();
    _extras.clear();
    _history.clear();
    live = null;
    arriving = null;
    tagHoldMs = 0;
    _friendScript.clear();
    notifyListeners();
  }

  /// Queues the fake friend's lines again.
  void replayFriend() {
    _finished.removeWhere((s) => s.author == friend.id);
    arriving = null;
    _friendScript
      ..clear()
      ..addAll(fakeFriendLines());
    notifyListeners();
  }

  /// Moves the friend's play-in forward by [deltaMs]. With [instant] (reduced
  /// motion) every queued line lands at once. Returns true while there is still
  /// something to play or a tag to hold, so the caller keeps ticking.
  bool tickFriend(int deltaMs, {bool instant = false}) {
    if (synced) {
      if (tagHoldMs > 0) {
        tagHoldMs = math.max(0, tagHoldMs - deltaMs);
        if (tagHoldMs == 0) notifyListeners();
      }
      return tagHoldMs > 0;
    }
    if (instant && (arriving != null || _friendScript.isNotEmpty)) {
      if (arriving != null) _finished.add(arriving!);
      _finished.addAll(_friendScript);
      _friendScript.clear();
      arriving = null;
      tagHoldMs = Motion.drawingTagHold.inMilliseconds;
      notifyListeners();
      return true;
    }
    if (arriving == null && _friendScript.isNotEmpty) {
      arriving = _friendScript.removeAt(0);
      arrivingMs = 0;
    }
    final line = arriving;
    if (line != null) {
      arrivingMs += deltaMs;
      if (arrivingMs >= line.durationMs) {
        _finished.add(line);
        arriving = null;
        tagHoldMs = Motion.drawingTagHold.inMilliseconds;
      }
      notifyListeners();
      return true;
    }
    if (tagHoldMs > 0) {
      tagHoldMs = math.max(0, tagHoldMs - deltaMs);
      if (tagHoldMs == 0) notifyListeners();
      return true;
    }
    return false;
  }

  /// Erases along the eraser's path since its last position, on anyone's lines.
  /// Lines are tested segment by segment, so a fast, sparse line is still hit.
  /// The whole-line eraser removes each line it touches; the part eraser
  /// removes only the points it passes over and keeps the pieces around them.
  void _eraseTo(Offset to) {
    final from = _lastErase ?? to;
    _lastErase = to;
    final action = _erasing ??= _Action();
    // Both erasers take a text or photo away whole.
    final hitExtras = _extras
        .where((e) => e.hitBy(from, to, eraserReach))
        .toList();
    for (final extra in hitExtras) {
      _extras.remove(extra);
      if (_session != null) {
        _gestureRemoved.add(extra.id);
      } else if (!action.addedExtras.remove(extra)) {
        action.removedExtras.add(extra);
      }
    }
    final hit = _finished
        // The eraser works on anyone's lines (PLAN.md section 1; decision 0011).
        .where((s) => _lineNear(s, from, to, eraserReach))
        .toList();
    if (hit.isEmpty) {
      if (hitExtras.isNotEmpty) notifyListeners();
      return;
    }
    for (final line in hit) {
      final index = _finished.indexOf(line);
      _finished.removeAt(index);
      action.remove(line);
      final origin = _trackRemoved(line);
      if (tool == Tool.erasePart) {
        final pieces = _piecesOutside(line, from, to, newId: _newPieceId);
        _finished.insertAll(index, pieces);
        action.added.addAll(pieces);
        if (origin != null) {
          for (final piece in pieces) {
            _pieceOrigin[piece.id!] = origin;
          }
        }
      }
    }
    notifyListeners();
  }

  // ---- Synced mode ----

  /// A new id for an erase piece in synced mode, or null in the demo.
  String? _newPieceId() => _session?.engine.ids.next();

  /// Notes that the gesture removed [line]; returns the visible item it stands for
  /// (itself, or for a piece made earlier in this gesture, the item that piece came from).
  String? _trackRemoved(InkStroke line) {
    final id = line.id;
    if (_session == null || id == null) return null;
    final origin = _pieceOrigin.remove(id);
    if (origin != null) {
      return origin; // a piece of this gesture: never sent on its own
    }
    _gestureRemoved.add(id);
    return id;
  }

  /// Finger up in synced mode: my line becomes a stroke operation, or the erase gesture one
  /// erase operation (removed items plus the pieces left of them).
  void _upSynced(LiveSession session, {required bool erasing}) {
    if (erasing) {
      final removed = _gestureRemoved.toList();
      final pieces = <ErasePiece>[
        for (final line in _finished)
          if (_pieceOrigin[line.id] case final origin?)
            ErasePiece(
              id: line.id!,
              of: origin,
              points: <OpPoint>[
                for (final p in line.points)
                  OpPoint(p.x, p.y, p.ms, p.pressure),
              ],
            ),
      ];
      _pieceOrigin.clear();
      _gestureRemoved.clear();
      if (removed.isNotEmpty) {
        unawaited(
          session.engine.add(
            session.engine.newErase(removed: removed, pieces: pieces),
          ),
        );
      } else if (_engineChangedDuringGesture) {
        _onEngineChange();
      }
      _engineChangedDuringGesture = false;
      return;
    }
    if (live == null) return;
    live = null;
    // The engine shows the new stroke at once (pending), through _onEngineChange.
    unawaited(session.up());
  }

  /// The engine's lines changed. During an erase gesture this waits until finger up.
  void _onEngineChange() {
    if (_erasing != null) {
      _engineChangedDuringGesture = true;
      return;
    }
    _rebuildFromEngine();
    notifyListeners();
  }

  /// Makes the painted lines, texts and photos from the engine's visible items.
  void _rebuildFromEngine() {
    final session = _session;
    if (session == null) return;
    _showItems(session.engine.visible);
  }

  /// Shows [items]: lines (reusing unchanged ones from the cache), texts and photos.
  void _showItems(List<PageItem> items) {
    final next = <InkStroke>[];
    final seen = <String>{};
    _extras.clear();
    for (final item in items) {
      if (item.kind != OpKind.stroke) {
        final extra = BoardExtra.fromItem(item);
        if (extra != null) _extras.add(extra);
        continue;
      }
      if (item.points.isEmpty) continue;
      seen.add(item.id);
      next.add(_itemCache.putIfAbsent(item.id, () => strokeFromItem(item)));
    }
    _itemCache.removeWhere((id, _) => !seen.contains(id));
    _finished
      ..clear()
      ..addAll(next);
    _loadMissingPhotos();
  }

  /// Friends' live lines or the people here changed.
  void _onLiveChange() {
    final session = _session;
    if (session == null) return;
    final wasDrawing = _friendsLive.isNotEmpty;
    final next = <InkStroke>[];
    final seen = <String>{};
    for (final line in session.ink.lines) {
      final key = '${line.from}|${line.id}';
      seen.add(key);
      var stroke = _liveCache[key];
      if (stroke == null || stroke.points.length != line.points.length) {
        stroke = _liveStroke(line);
        _liveCache[key] = stroke;
      }
      next.add(stroke);
    }
    _liveCache.removeWhere((key, _) => !seen.contains(key));
    _friendsLive = next;
    // Someone here whose name we do not know yet (joined after the last check): ask once.
    final unknown = <String>{
      ...session.link.peopleHere,
      for (final line in next) line.author,
    }.where((id) => !_names.containsKey(id) && _askedNames.add(id));
    if (unknown.isNotEmpty) onTrouble?.call();
    if (wasDrawing && next.isEmpty) {
      tagHoldMs = Motion.drawingTagHold.inMilliseconds;
    }
    notifyListeners();
  }

  /// A friend's unfinished line as a stroke to paint.
  static InkStroke _liveStroke(LiveLine line) {
    final style = LineStyles.fromKey(line.style);
    final color = line.color;
    final stroke = InkStroke(
      id: line.id,
      style: color == null ? style : style.withColor(Color(color)),
      author: line.from,
    );
    for (final p in line.points) {
      stroke.add(
        InkPoint(
          p[0].toDouble(),
          p[1].toDouble(),
          p[2].toInt(),
          p.length > 3 ? p[3].toDouble() : null,
        ),
      );
    }
    return stroke;
  }
}

/// How close the eraser must come to a line, in board widths (about a fingertip).
const double eraserReach = 0.04;

/// The parts of [line] that stay when the part eraser sweeps from [a] to [b]:
/// runs of points farther than [eraserReach], each with at least two points.
/// [newId] gives each piece its id in synced mode.
List<InkStroke> _piecesOutside(
  InkStroke line,
  Offset a,
  Offset b, {
  String? Function()? newId,
}) {
  final pieces = <InkStroke>[];
  InkStroke? current;
  for (final p in line.points) {
    final near = _pointToSegment(Offset(p.x, p.y), a, b) < eraserReach;
    if (near) {
      current = null;
      continue;
    }
    if (current == null) {
      current = InkStroke(
        style: line.style,
        author: line.author,
        id: newId?.call(),
      );
      pieces.add(current);
    }
    current.add(p);
  }
  return pieces.where((piece) => piece.points.length >= 2).toList();
}

/// True if any segment of [line] comes within [reach] of the segment [a]-[b].
bool _lineNear(InkStroke line, Offset a, Offset b, double reach) {
  final pts = line.points;
  for (var i = 0; i < pts.length; i++) {
    final p = Offset(pts[i].x, pts[i].y);
    final q = i + 1 < pts.length ? Offset(pts[i + 1].x, pts[i + 1].y) : p;
    if (segmentDistance(p, q, a, b) < reach) return true;
  }
  return false;
}

/// The shortest distance between segments [p]-[q] and [a]-[b] (they may be points).
double segmentDistance(Offset p, Offset q, Offset a, Offset b) {
  if (_segmentsCross(p, q, a, b)) return 0;
  return <double>[
    _pointToSegment(p, a, b),
    _pointToSegment(q, a, b),
    _pointToSegment(a, p, q),
    _pointToSegment(b, p, q),
  ].reduce(math.min);
}

/// Distance from point [o] to segment [a]-[b].
double _pointToSegment(Offset o, Offset a, Offset b) {
  final ab = b - a;
  final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
  if (len2 == 0) return (o - a).distance;
  final t = (((o - a).dx * ab.dx + (o - a).dy * ab.dy) / len2).clamp(0.0, 1.0);
  return (o - (a + ab * t)).distance;
}

/// True if segments [p]-[q] and [a]-[b] properly cross.
bool _segmentsCross(Offset p, Offset q, Offset a, Offset b) {
  double side(Offset o, Offset s, Offset e) =>
      (e.dx - s.dx) * (o.dy - s.dy) - (e.dy - s.dy) * (o.dx - s.dx);
  final d1 = side(a, p, q);
  final d2 = side(b, p, q);
  final d3 = side(p, a, b);
  final d4 = side(q, a, b);
  return d1 * d2 < 0 && d3 * d4 < 0;
}

/// The fake friend's two lines: a loose loop and an underline, timed like a real hand.
List<InkStroke> fakeFriendLines() {
  final loop = InkStroke(
    style: BoardModel.friend.style,
    author: BoardModel.friend.id,
  );
  for (var i = 0; i <= 60; i++) {
    final t = i / 60;
    final angle = t * math.pi * 2.6;
    final radius = 0.14 + 0.06 * t;
    loop.add(
      InkPoint(
        0.55 + radius * math.cos(angle) + 0.18 * t,
        0.55 + radius * math.sin(angle) * 0.8,
        (i * 22 + 14 * math.sin(t * 9)).round(),
      ),
    );
  }
  final underline = InkStroke(
    style: BoardModel.friend.style,
    author: BoardModel.friend.id,
  );
  for (var i = 0; i <= 24; i++) {
    final t = i / 24;
    underline.add(
      InkPoint(0.18 + 0.6 * t, 0.95 + 0.03 * math.sin(t * 5), i * 18),
    );
  }
  return <InkStroke>[loop, underline];
}

/// A ready-made line of mine for the "two people drawing" demo state.
InkStroke fakeMyLine() {
  final line = InkStroke(style: BoardModel.me.style, author: BoardModel.me.id);
  // Many close points, like a real finger at 120 Hz, so the brush keeps its weight.
  for (var i = 0; i <= 120; i++) {
    final t = i / 120;
    line.add(
      InkPoint(
        0.1 + 0.8 * t,
        0.95 - 0.5 * math.sin(t * math.pi * 1.5) * (1 - 0.3 * t),
        i * 8,
      ),
    );
  }
  return line;
}
