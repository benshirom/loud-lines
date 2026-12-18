// Live points: my line under the finger, sent in batches while someone else is on the board, and
// friends' lines arriving the same way (decision 0004, sync rules 5 and 6; COST-1, COST-2).
// Owns batching (one batch per tick, at most 5 per second, hints inside it), checking what friends
// send, and the friends' unfinished lines.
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

/// Limits on what a friend may send in one batch (members only can send, but a broken or hostile
/// app must not crash or flood the receiver; reviewer, Phase 4).
const int maxSegmentsPerBatch = 20;
const int maxPointsPerSegment = 2000;
const int maxPointsPerLine = 20000;

/// A checked batch from a friend: its line segments and an optional "new operation" hint.
class LiveBatch {
  const LiveBatch(this.segments, this.hintPage, this.hintSeq);

  final List<LiveSegment> segments;
  final String? hintPage;
  final int? hintSeq;
}

/// Reads a friend's batch, or returns null when anything in it is broken (then all of it is ignored,
/// so a batch is never half applied).
LiveBatch? parseLiveBatch(Object? raw) {
  try {
    final batch = raw! as Map;
    final segments = <LiveSegment>[];
    final lines = (batch['l'] ?? const <Object?>[]) as List;
    if (lines.length > maxSegmentsPerBatch) return null;
    for (final line in lines) {
      final json = Map<String, Object?>.from(line! as Map);
      final id = json['id'];
      final points = json['p'];
      if (id is! String || id.isEmpty || id.length > 64) return null;
      if (points is! List || points.length > maxPointsPerSegment) return null;
      for (final point in points) {
        if (point is! List || point.length < 3 || point.length > 4) return null;
        for (final v in point) {
          if (v is! num || !v.isFinite || v.abs() > 1e7) return null;
        }
      }
      if (json['st'] != null && json['st'] is! String) return null;
      if (json['c'] != null && json['c'] is! num) return null;
      segments.add(LiveSegment.fromJson(json));
    }
    String? page;
    int? seq;
    final op = batch['op'];
    if (op != null) {
      final hint = op as Map;
      if (hint['page'] is! String || hint['seq'] is! num) return null;
      page = hint['page'] as String;
      seq = (hint['seq'] as num).toInt();
    }
    return LiveBatch(segments, page, seq);
  } on Object {
    return null;
  }
}

/// Gathers my live points and gives out at most one batch per [tick].
class LiveBatcher {
  final List<LiveSegment> _ready = <LiveSegment>[];
  String? _id;
  String? _style;
  int? _color;
  bool _first = false;
  final List<List<num>> _points = <List<num>>[];

  String? _hintPage;
  int? _hintSeq;

  /// Batches given out, and batches thrown away because nobody else was there (COST-1).
  int sent = 0;
  int dropped = 0;

  /// Batches that carried a "new operation" hint.
  int hintsSent = 0;

  /// One of my operations was stored as [seq] on [page]. The hint rides in the next batch, so it
  /// costs no message of its own and always arrives with (or after) the end of the line.
  void hint(String page, int seq) {
    if (_hintPage == page && (_hintSeq ?? 0) >= seq) return;
    _hintPage = page;
    _hintSeq = seq;
  }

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
    if (_ready.isEmpty && _hintPage == null) return null;
    final segments = List<LiveSegment>.of(_ready);
    final page = _hintPage;
    final seq = _hintSeq;
    _ready.clear();
    _hintPage = null;
    _hintSeq = null;
    if (!othersHere) {
      dropped++;
      return null;
    }
    sent++;
    if (page != null) hintsSent++;
    return <String, Object?>{
      if (segments.isNotEmpty)
        'l': <Map<String, Object?>>[for (final s in segments) s.toJson()],
      if (page != null) 'op': <String, Object?>{'page': page, 'seq': seq},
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

/// Friends' unfinished lines, kept per sender. A line goes away when its stroke operation arrives
/// through sync (the database is the truth), when its sender leaves, or when nothing was heard for
/// [staleMs]. A late batch for a line that already landed is ignored.
class LiveInk {
  LiveInk({this.staleMs = 10000});

  final int staleMs;
  final Map<String, LiveLine> _lines = <String, LiveLine>{};

  /// Ids of lines that landed lately (newest last), so a late batch cannot bring one back.
  final List<String> _landed = <String>[];
  final Set<String> _landedSet = <String>{};
  static const int _landedMemory = 2000;

  Iterable<LiveLine> get lines => _lines.values;

  /// Adds a checked batch from [from] heard at [nowMs]; a broken batch is ignored whole.
  /// Returns the hint it carried, if any.
  LiveBatch? receive(String from, Object? raw, int nowMs) {
    final batch = parseLiveBatch(raw);
    if (batch == null) return null;
    for (final segment in batch.segments) {
      if (_landedSet.contains(segment.id)) continue;
      // Broadcast carries no server-checked sender, so "from" is what the sender wrote: keying by
      // it keeps one sender's points out of another's line unless it lies about who it is.
      final line = _lines.putIfAbsent(
        '$from|${segment.id}',
        () => LiveLine(segment.id, from),
      );
      if (line.points.length + segment.points.length > maxPointsPerLine) {
        continue;
      }
      line
        ..style = segment.style ?? line.style
        ..color = segment.color ?? line.color
        ..ended = line.ended || segment.ended
        ..lastHeardMs = nowMs;
      line.points.addAll(segment.points);
    }
    return batch;
  }

  /// The stroke operation [id] arrived through sync: its live copy is no longer needed.
  void landed(String id) {
    _lines.removeWhere((_, line) => line.id == id);
    if (_landedSet.add(id)) {
      _landed.add(id);
      if (_landed.length > _landedMemory) {
        _landedSet.remove(_landed.removeAt(0));
      }
    }
  }

  /// Drops lines not heard from for [staleMs] (a friend who left mid-line, or a lost batch).
  void dropStale(int nowMs) =>
      _lines.removeWhere((_, line) => nowMs - line.lastHeardMs > staleMs);

  /// Drops everything [from] was drawing (they left the board).
  void dropFrom(String from) =>
      _lines.removeWhere((_, line) => line.from == from);

  /// Drops every live line (the page was cleared).
  void clear() => _lines.clear();
}
