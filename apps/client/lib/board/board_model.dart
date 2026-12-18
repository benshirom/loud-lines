// The demo board for Phase 2: my lines, a fake friend whose lines play in, pen choice and undo.
// Owns board state only; no network. Real sync replaces the fake friend in Phase 4.
// Used by board_view.dart and board_screen.dart.

import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../design/tokens.dart';
import '../line/ink_stroke.dart';
import '../line/line_style.dart';

/// The board's shape: 1 board width wide and this many board widths tall.
/// Every point on the board has 0 <= x <= 1 and 0 <= y <= boardHeight.
const double boardHeight = 1.6;

/// A person on the board, with the line personality they draw with.
class Person {
  const Person({required this.id, required this.style});

  final String id;
  final LineStyle style;
}

/// What the local person is holding.
enum Tool { pen, eraser }

/// One thing I did that undo can take back: lines added or lines erased.
class _Action {
  _Action.added(InkStroke line) : added = line, erased = const <InkStroke>[];
  _Action.erased(this.erased) : added = null;

  final InkStroke? added;
  final List<InkStroke> erased;
}

/// Board state: finished lines, the line under my finger, and the friend's arriving line.
class BoardModel extends ChangeNotifier {
  /// A board; with [withFakeFriend] the friend's demo lines wait to play in.
  BoardModel({bool withFakeFriend = true}) {
    if (withFakeFriend) _friendScript.addAll(fakeFriendLines());
  }

  /// Me: the first to join, so I get the brush.
  static const Person me = Person(id: 'me', style: LineStyles.brush);

  /// The fake friend: second to join, so they get the fine liner.
  static const Person friend = Person(
    id: 'friend',
    style: LineStyles.fineLiner,
  );

  /// The pens I can pick; my personality stays, only the color changes.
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

  DateTime? _liveStart;
  Offset? _lastErase;

  /// Finished lines, oldest first. Read only: change them through the methods.
  List<InkStroke> get finished => List<InkStroke>.unmodifiable(_finished);

  /// The friend's lines still waiting to play.
  bool get friendWaiting => _friendScript.isNotEmpty;

  /// True when nothing is drawn and nothing is arriving.
  bool get isEmpty => _finished.isEmpty && live == null && arriving == null;

  /// True while a friend's line plays in, and for a short hold after it lands.
  bool get friendIsDrawing => arriving != null || tagHoldMs > 0;

  /// True when the friend has drawn anything here.
  bool get friendIsHere =>
      friendIsDrawing || _finished.any((s) => s.author == friend.id);

  /// Where the friend's pen is or last was, in board widths; null if nowhere.
  Offset? get friendTip {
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

  /// Picks a pen color and switches back to the pen.
  void pickPen(Color color) {
    penColor = color;
    tool = Tool.pen;
    notifyListeners();
  }

  /// Switches to the eraser.
  void pickEraser() {
    tool = Tool.eraser;
    notifyListeners();
  }

  /// Starts a line, or erases, at [x], [y] in board widths.
  void down(double x, double y) {
    if (tool == Tool.eraser) {
      _lastErase = null;
      _eraseTo(Offset(x, y));
      return;
    }
    _liveStart = DateTime.now();
    live = InkStroke(style: me.style.withColor(penColor), author: me.id)
      ..add(InkPoint(x, y, 0));
    notifyListeners();
  }

  /// Adds a point to my line, or keeps erasing.
  void move(double x, double y) {
    if (tool == Tool.eraser) {
      _eraseTo(Offset(x, y));
      return;
    }
    final line = live;
    if (line == null) return;
    final ms = DateTime.now().difference(_liveStart!).inMilliseconds;
    line.add(InkPoint(x, y, ms));
    notifyListeners();
  }

  /// Finishes my line, or ends an erase.
  void up() {
    _lastErase = null;
    final line = live;
    if (line == null) return;
    _finished.add(line);
    _history.add(_Action.added(line));
    live = null;
    notifyListeners();
  }

  /// Takes back my last action: removes a line I drew, or brings back lines I erased.
  void undo() {
    if (_history.isEmpty) return;
    final action = _history.removeLast();
    final added = action.added;
    if (added != null) {
      _finished.remove(added);
    } else {
      _finished.addAll(action.erased);
    }
    notifyListeners();
  }

  /// Clears everything, for the "empty board" demo.
  void clear() {
    _finished.clear();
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

  /// Erases my lines touched by the eraser's path since its last position.
  /// Lines are tested segment by segment, so a fast, sparse line is still hit.
  void _eraseTo(Offset to) {
    const reach = 0.04;
    final from = _lastErase ?? to;
    _lastErase = to;
    final hit = _finished
        .where((s) => s.author == me.id && _lineNear(s, from, to, reach))
        .toList();
    if (hit.isEmpty) return;
    _finished.removeWhere(hit.contains);
    _history.add(_Action.erased(hit));
    notifyListeners();
  }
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
