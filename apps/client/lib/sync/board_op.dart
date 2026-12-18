// One board operation as it is stored on the server (decision 0011): stroke, erase, text, photo or undo.
// Owns the operation fields and the JSON form of each payload; pure Dart, no Flutter, no network.
// Used by page_state.dart (what is visible), the sync service and the SYNC-2 simulation.

/// The kinds of operation the app sends. "clear" is not one: clear_page() closes the page instead.
enum OpKind { stroke, erase, text, photo, undo }

/// One input point in board space (x 0..1, y 0..1.6), its time from the line start in ms,
/// and real pen pressure (0..1) or null for a finger or mouse.
class OpPoint {
  const OpPoint(this.x, this.y, this.ms, [this.pressure]);

  final double x;
  final double y;
  final int ms;
  final double? pressure;

  /// The stored form: [x, y, ms] or [x, y, ms, pressure], rounded to keep payloads small.
  List<num> toJson() => <num>[
    _round(x),
    _round(y),
    ms,
    if (pressure != null) _round(pressure!),
  ];

  /// Reads the stored form; throws FormatException when it is not a point.
  static OpPoint fromJson(Object? json) {
    if (json is! List || json.length < 3) throw const FormatException('point');
    return OpPoint(
      (json[0] as num).toDouble(),
      (json[1] as num).toDouble(),
      (json[2] as num).toInt(),
      json.length > 3 ? (json[3] as num).toDouble() : null,
    );
  }

  /// 4 decimals: 1/10000 of the board width, finer than any screen pixel.
  static double _round(double v) => (v * 10000).roundToDouble() / 10000;
}

/// What is left of a partly erased item: a new id, the item it came from, and its points.
class ErasePiece {
  const ErasePiece({required this.id, required this.of, required this.points});

  final String id;
  final String of;
  final List<OpPoint> points;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'of': of,
    'points': <List<num>>[for (final p in points) p.toJson()],
  };

  static ErasePiece fromJson(Object? json) {
    final map = json as Map<String, Object?>;
    return ErasePiece(
      id: map['id'] as String,
      of: map['of'] as String,
      points: <OpPoint>[
        for (final p in map['points'] as List) OpPoint.fromJson(p),
      ],
    );
  }
}

/// One operation. [pageSeq] is null until the server has stored it.
class BoardOp {
  const BoardOp({
    required this.id,
    required this.pageId,
    required this.authorId,
    required this.kind,
    required this.payload,
    this.pageSeq,
  });

  final String id;
  final String pageId;

  /// The author, or null when the author deleted their account (the line stays).
  final String? authorId;
  final OpKind kind;
  final Map<String, Object?> payload;
  final int? pageSeq;

  bool get isConfirmed => pageSeq != null;

  /// The same operation as stored by the server under [seq].
  BoardOp confirmed(int seq) => BoardOp(
    id: id,
    pageId: pageId,
    authorId: authorId,
    kind: kind,
    payload: payload,
    pageSeq: seq,
  );

  /// A new line.
  static BoardOp stroke({
    required String id,
    required String pageId,
    required String authorId,
    required String style,
    required int color,
    required List<OpPoint> points,
  }) => BoardOp(
    id: id,
    pageId: pageId,
    authorId: authorId,
    kind: OpKind.stroke,
    payload: <String, Object?>{
      'style': style,
      'color': color,
      'points': <List<num>>[for (final p in points) p.toJson()],
    },
  );

  /// An erase: items that go away, and the pieces left of partly erased ones.
  static BoardOp erase({
    required String id,
    required String pageId,
    required String authorId,
    required List<String> removed,
    List<ErasePiece> pieces = const <ErasePiece>[],
  }) => BoardOp(
    id: id,
    pageId: pageId,
    authorId: authorId,
    kind: OpKind.erase,
    payload: <String, Object?>{
      'removed': removed,
      'pieces': <Map<String, Object?>>[for (final p in pieces) p.toJson()],
    },
  );

  /// A text on the board at [x], [y] (its top-left corner, board space); [size] in board widths.
  static BoardOp text({
    required String id,
    required String pageId,
    required String authorId,
    required String text,
    required double x,
    required double y,
    required double size,
    required int color,
  }) => BoardOp(
    id: id,
    pageId: pageId,
    authorId: authorId,
    kind: OpKind.text,
    payload: <String, Object?>{
      'text': text,
      'x': OpPoint._round(x),
      'y': OpPoint._round(y),
      'size': OpPoint._round(size),
      'color': color,
    },
  );

  /// A photo on the board: [path] in the board-files bucket (it must start with the board id),
  /// placed at [x], [y] with width [w] and height [h], all in board space.
  static BoardOp photo({
    required String id,
    required String pageId,
    required String authorId,
    required String path,
    required double x,
    required double y,
    required double w,
    required double h,
  }) => BoardOp(
    id: id,
    pageId: pageId,
    authorId: authorId,
    kind: OpKind.photo,
    payload: <String, Object?>{
      'path': path,
      'x': OpPoint._round(x),
      'y': OpPoint._round(y),
      'w': OpPoint._round(w),
      'h': OpPoint._round(h),
    },
  );

  /// Takes back the author's own operation [target].
  static BoardOp undo({
    required String id,
    required String pageId,
    required String authorId,
    required String target,
  }) => BoardOp(
    id: id,
    pageId: pageId,
    authorId: authorId,
    kind: OpKind.undo,
    payload: <String, Object?>{'target': target},
  );

  /// The row sent to the operations table (the server adds seq, page_seq and the time).
  Map<String, Object?> toInsertRow(String boardId) => <String, Object?>{
    'id': id,
    'board_id': boardId,
    'page_id': pageId,
    'author_id': authorId,
    'kind': kind.name,
    'payload': payload,
  };

  /// Reads a row from the operations table, or from the local outbox file.
  static BoardOp fromRow(Map<String, Object?> row) => BoardOp(
    id: row['id'] as String,
    pageId: row['page_id'] as String,
    authorId: row['author_id'] as String?,
    kind: OpKind.values.byName(row['kind'] as String),
    payload: Map<String, Object?>.from(row['payload'] as Map),
    pageSeq: (row['page_seq'] as num?)?.toInt(),
  );

  /// The local file form: the insert row plus page_seq when known.
  Map<String, Object?> toLocalJson() => <String, Object?>{
    'id': id,
    'page_id': pageId,
    'author_id': authorId,
    'kind': kind.name,
    'payload': payload,
    if (pageSeq != null) 'page_seq': pageSeq,
  };

  /// The undo target id, or null for other kinds.
  String? get undoTarget =>
      kind == OpKind.undo ? payload['target'] as String? : null;

  /// Item ids an erase takes away (empty for other kinds).
  List<String> get removedIds => kind == OpKind.erase
      ? <String>[
          for (final id in (payload['removed'] as List? ?? const <Object?>[]))
            id as String,
        ]
      : const <String>[];

  /// Pieces an erase leaves (empty for other kinds).
  List<ErasePiece> get pieces => kind == OpKind.erase
      ? <ErasePiece>[
          for (final p in (payload['pieces'] as List? ?? const <Object?>[]))
            ErasePiece.fromJson(p),
        ]
      : const <ErasePiece>[];

  /// Points of a stroke (empty for other kinds).
  List<OpPoint> get points => kind == OpKind.stroke
      ? <OpPoint>[
          for (final p in (payload['points'] as List? ?? const <Object?>[]))
            OpPoint.fromJson(p),
        ]
      : const <OpPoint>[];
}
