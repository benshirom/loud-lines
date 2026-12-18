// Live points: my line under the finger, sent in batches while someone else is on the board, and
// friends' lines arriving the same way (decision 0004, sync rules 5 and 6; COST-1, COST-2).
// Owns batching (one batch per tick, at most 5 per second) and the friends' unfinished lines.
// Pure Dart; the timer and the channel are given from outside. Used by live_session.dart.

/// One line in a live batch: the stroke operation's id (made when the finger goes down), its points
/// since the last batch as [x, y, ms] or [x, y, ms, pressure], and whether it ended.
class LiveSegment {
  const LiveSegment({
    required this.id,
    required this.points,
    required this.ended,
    this.style,
    this.color,
  });

  final String id;
  final List<List<num>> points;
  final bool ended;

  /// Sent with the first segment of a line only.
  final String? style;
  final int? color;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'p': points,
    if (ended) 'e': true,
    if (style != null) 'st': style,
    if (color != null) 'c': color,
  };

  static LiveSegment fromJson(Map<String, Object?> json) => LiveSegment(
    id: json['id']! as String,
    points: <List<num>>[
      for (final p in json['p']! as List<Object?>)
        <num>[for (final v in p! as List<Object?>) v! as num],
    ],
    ended: json['e'] == true,
    style: json['st'] as String?,
    color: (json['c'] as num?)?.toInt(),
  );
}

/// Gathers my live points and gives out at most one batch per [tick].
class LiveBatcher {
  final List<LiveSegment> _ready = <LiveSegment>[];
  String? _id;
  String? _style;
  int? _color;
  bool _first = false;
  final List<List<num>> _points = <List<num>>[];

  /// Batches given out, and batches thrown away because nobody else was there (COST-1).
  int sent = 0;
  int dropped = 0;

  /// My finger went down: a new line with the stroke operation's id [id].
  /// The rest of the previous line is not sent now: it goes in the next batch with this one.
  void down(String id, String style, int color, List<num> point) {
    _closeCurrent(ended: false);
    _id = id;
    _style = style;
    _color = color;
    _first = true;
    _points.add(point);
  }

  /// My finger moved.
  void move(List<num> point) {
    if (_id != null) _points.add(point);
  }

  /// My finger went up: the line ends in the next batch.
  void up() => _closeCurrent(ended: true);

  /// Called every 200 ms. Returns the batch to send, or null when there is nothing to send or
  /// nobody else is on the board (then the points are thrown away: alone, nothing goes out).
  Map<String, Object?>? tick({required bool othersHere}) {
    if (_points.isNotEmpty && _id != null) {
      _ready.add(_segment(ended: false));
      _points.clear();
    }
    if (_ready.isEmpty) return null;
    final segments = List<LiveSegment>.of(_ready);
    _ready.clear();
    if (!othersHere) {
      dropped++;
      return null;
    }
    sent++;
    return <String, Object?>{
      'l': <Map<String, Object?>>[for (final s in segments) s.toJson()],
    };
  }

  /// Moves the current line's points to the ready list, ending it when [ended].
  void _closeCurrent({required bool ended}) {
    if (_id == null) return;
    if (_points.isNotEmpty || ended) _ready.add(_segment(ended: ended));
    _points.clear();
    if (ended) _id = null;
  }

  LiveSegment _segment({required bool ended}) {
    final segment = LiveSegment(
      id: _id!,
      points: List<List<num>>.of(_points),
      ended: ended,
      style: _first ? _style : null,
      color: _first ? _color : null,
    );
    _first = false;
    return segment;
  }
}

/// A friend's line that is still arriving.
class LiveLine {
  LiveLine(this.id, this.from);

  final String id;

  /// Who draws it (user id).
  final String from;
  String? style;
  int? color;
  final List<List<num>> points = <List<num>>[];
  bool ended = false;

  /// When the last batch for it came, in ms (lines that stop arriving are dropped).
  int lastHeardMs = 0;
}

/// Friends' unfinished lines. A line goes away when its stroke operation arrives through sync
/// (the database is the truth), or when nothing was heard for [staleMs].
class LiveInk {
  LiveInk({this.staleMs = 10000});

  final int staleMs;
  final Map<String, LiveLine> _lines = <String, LiveLine>{};

  Iterable<LiveLine> get lines => _lines.values;

  /// Adds a batch from [from] heard at [nowMs].
  void receive(String from, Map<String, Object?> batch, int nowMs) {
    for (final raw in batch['l'] as List<Object?>? ?? const <Object?>[]) {
      final segment = LiveSegment.fromJson(
        Map<String, Object?>.from(raw! as Map),
      );
      final line = _lines.putIfAbsent(
        segment.id,
        () => LiveLine(segment.id, from),
      );
      if (line.from != from) {
        continue; // ids are per line; another sender cannot add to it
      }
      line
        ..style = segment.style ?? line.style
        ..color = segment.color ?? line.color
        ..ended = line.ended || segment.ended
        ..lastHeardMs = nowMs;
      line.points.addAll(segment.points);
    }
  }

  /// The stroke operation [id] arrived through sync: its live copy is no longer needed.
  void landed(String id) => _lines.remove(id);

  /// Drops lines not heard from for [staleMs] (a friend who left mid-line, or a lost batch).
  void dropStale(int nowMs) =>
      _lines.removeWhere((_, line) => nowMs - line.lastHeardMs > staleMs);

  /// Drops everything [from] was drawing (they left the board).
  void dropFrom(String from) =>
      _lines.removeWhere((_, line) => line.from == from);
}
