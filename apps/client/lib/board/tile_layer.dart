// The baked layer of the board: finished lines and photos drawn once into a grid of tile images.
// Owns the tiles, which tiles a change touches, and rebuilding them a few per frame.
// Used by board_view.dart (decision 0014; S1 found a full rebuild freezes the line for ~80 ms).

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/scheduler.dart';

import '../design/tokens.dart';
import '../line/ink_stroke.dart';
import 'board_extra.dart';

/// One tile side in board widths: 8 tiles across, 13 rows down a 1 x 1.6 board.
/// Small tiles keep each rebuild (lines are drawn again on the raster thread) to a few ms.
const double tileSide = 0.125;

/// How many changed tiles are drawn again per frame. The rest keep their old image a little
/// longer, so one undo or erase never makes a single frame late (PERF-3).
const int rebuildsPerFrame = 2;

/// How many new lines may be drawn on top of a tile's image before the tile is drawn again from
/// its lines. Each "on top" image keeps the image under it alive (its picture draws it), so
/// without this a long drawing session would keep every old tile image in memory (review C1).
const int maxOnTop = 12;

/// Paints a photo in its box (board widths times [unit]); a photo still loading is an empty frame.
void paintPhoto(Canvas canvas, BoardExtra photo, ui.Image? image, double unit) {
  final box = Rect.fromLTWH(
    photo.x * unit,
    photo.y * unit,
    photo.w * unit,
    photo.h * unit,
  );
  if (image != null) {
    paintImage(canvas: canvas, rect: box, image: image, fit: BoxFit.cover);
  }
  canvas.drawRect(
    box,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = Sizes.border
      ..color = Ink.black,
  );
}

/// One square of the board and its image.
class _Tile {
  _Tile(this.rect);

  /// Where the tile sits, in logical pixels from the board's top-left corner.
  final Rect rect;

  /// The baked photos and lines of this tile, in device pixels; null before the first build.
  ui.Image? image;

  /// True when the image is out of date and the tile waits in the rebuild queue.
  bool dirty = false;

  /// Lines drawn on top of the image since it was last drawn from scratch; see [maxOnTop].
  int onTop = 0;
}

/// A photo as the tiles see it: where it is and which loaded image it shows.
class _PhotoKey {
  _PhotoKey(this.extra, this.image, double unit)
    : box = Rect.fromLTWH(
        extra.x * unit,
        extra.y * unit,
        extra.w * unit,
        extra.h * unit,
      ).inflate(Sizes.border);

  final BoardExtra extra;
  final ui.Image? image;
  final Rect box;

  /// Same photo, same place, same image.
  bool sameAs(_PhotoKey other) =>
      extra.id == other.extra.id &&
      extra.path == other.extra.path &&
      box == other.box &&
      identical(image, other.image);
}

/// Asks for [callback] after the next frame (the default way the layer spreads rebuilds).
void _afterNextFrame(VoidCallback callback) {
  SchedulerBinding.instance
    ..addPostFrameCallback((_) => callback())
    ..scheduleFrame();
}

/// The grid of tile images under the live lines. Call [sync] whenever the board may have
/// changed. A new line is drawn onto the images it crosses at once (cheap: old image plus one
/// line). Any other change queues the touched tiles, and [rebuildsPerFrame] of them are drawn
/// again after each frame; until then a tile shows its old image for a frame or two.
/// Images are made with Picture.toImageSync: the UI thread only records drawing commands and
/// the raster thread makes the pixels.
class TileLayer extends ChangeNotifier {
  /// [nextFrame] runs a callback after the next frame; tests pass a plain timer.
  TileLayer({void Function(VoidCallback callback)? nextFrame})
    : _nextFrame = nextFrame ?? _afterNextFrame;

  final void Function(VoidCallback callback) _nextFrame;

  double _unit = 0;
  double _ratio = 1;
  double _height = 0;
  bool _disposed = false;
  bool _pumpAsked = false;

  List<_Tile> _tiles = <_Tile>[];
  final List<_Tile> _queue = <_Tile>[];
  List<InkStroke> _lines = const <InkStroke>[];
  final Map<InkStroke, Rect> _bounds = Map<InkStroke, Rect>.identity();
  List<_PhotoKey> _photos = const <_PhotoKey>[];

  /// Tiles queued for a redraw by any layer since the app started. The board benchmark reads it
  /// to check that an undo or erase really reached the tiles (review m4).
  static int queuedEver = 0;

  /// Set by a line change that kept no line; [sync] then draws every queued tile at once.
  bool _drawAllNow = false;

  /// How many tile images were made; for tests and PERF-3.
  int builds = 0;

  /// How many of them were drawn from scratch (from the lines, not on top); for tests.
  int rebuilds = 0;

  /// Number of tiles waiting to be drawn again; for tests.
  int get queued => _queue.length;

  /// Number of tiles; for tests.
  int get tileCount => _tiles.length;

  /// Completes when no tile waits to be drawn again.
  Future<void> get idle async {
    while (!_disposed && _queue.isNotEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  /// Brings the tiles up to date with [lines] (in paint order) and the photos among [extras].
  /// [unit] is one board width in logical pixels, [ratio] the device pixel ratio, [height]
  /// the board height in board widths. Cheap when nothing changed: one pass over the lists.
  void sync({
    required List<InkStroke> lines,
    required List<BoardExtra> extras,
    required Map<String, ui.Image> photoImages,
    required double unit,
    required double ratio,
    required double height,
  }) {
    if (_disposed || unit <= 0) return;
    var changed = false;
    if (unit != _unit || ratio != _ratio || height != _height) {
      _reset(unit, ratio, height);
      changed = true;
    }
    changed = _syncLines(lines) || changed;
    changed = _syncPhotos(extras, photoImages) || changed;
    if (!changed) return;
    if (_drawAllNow) {
      _drawAllNow = false;
      while (_queue.isNotEmpty) {
        _rebuild(_queue.first);
      }
    }
    _buildMissing();
    _askPump();
    notifyListeners();
  }

  /// Throws every tile away and lays out a new grid for a new size.
  void _reset(double unit, double ratio, double height) {
    _unit = unit;
    _ratio = ratio;
    _height = height;
    for (final tile in _tiles) {
      tile.image?.dispose();
    }
    final side = tileSide * unit;
    final cols = (1 / tileSide).ceil();
    final rows = (height / tileSide).ceil();
    _tiles = <_Tile>[
      for (var r = 0; r < rows; r++)
        for (var c = 0; c < cols; c++)
          _Tile(Rect.fromLTWH(c * side, r * side, side, side)),
    ];
    _queue.clear();
    _bounds.clear();
    _lines = const <InkStroke>[];
    _photos = const <_PhotoKey>[];
  }

  /// Finds what changed in the line list. New lines at the end are drawn onto their tiles'
  /// images now; any other change (undo, erase, a friend's undo) queues the touched tiles.
  bool _syncLines(List<InkStroke> lines) {
    final old = _lines;
    if (_sameList(old, lines)) return false;
    _lines = List<InkStroke>.of(lines);
    if (lines.length >= old.length && _samePrefix(old, lines)) {
      // Many lines at once (a board opening with its history): draw their tiles from the lines
      // now, not as thousands of on-top images followed by a slow queue (re-check Minor 1).
      if (lines.length - old.length > maxOnTop) {
        for (var i = old.length; i < lines.length; i++) {
          _tilesTouching(_boundsOf(lines[i])).forEach(_queueTile);
        }
        _drawAllNow = true;
        return true;
      }
      for (var i = old.length; i < lines.length; i++) {
        final line = lines[i];
        for (final tile in _tilesTouching(_boundsOf(line))) {
          // A queued tile is drawn again from all its lines, this one included.
          if (tile.dirty || tile.image == null) continue;
          if (tile.onTop >= maxOnTop) {
            _queueTile(
              tile,
            ); // drawn again from its lines, which ends the image chain
          } else {
            _addOnTop(tile, line);
          }
        }
      }
      return true;
    }
    final oldSet = Set<InkStroke>.identity()..addAll(old);
    final newSet = Set<InkStroke>.identity()..addAll(lines);
    // Lines that stayed but swapped order change what is on top where they cross. Two lines
    // whose order swapped cannot both keep their place among the kept lines, so the tiles
    // under every kept line that changed place cover every such crossing (review m2).
    final keptOld = old.where(newSet.contains).toList();
    final keptNew = lines.where(oldSet.contains).toList();
    // The same line twice in one list makes the kept lists differ in length; play safe.
    if (keptOld.length != keptNew.length) _tiles.forEach(_queueTile);
    for (var i = 0; i < keptNew.length && i < keptOld.length; i++) {
      if (!identical(keptOld[i], keptNew[i])) {
        _tilesTouching(_boundsOf(keptNew[i])).forEach(_queueTile);
      }
    }
    // Nothing kept (a clear, or another board): draw everything now, so old and new tiles
    // never show mixed together (review m3).
    if (keptNew.isEmpty) _drawAllNow = true;
    for (final line in old) {
      if (newSet.contains(line)) continue;
      final box = _bounds.remove(line);
      if (box != null) _tilesTouching(box).forEach(_queueTile);
    }
    for (final line in lines) {
      if (!oldSet.contains(line)) {
        _tilesTouching(_boundsOf(line)).forEach(_queueTile);
      }
    }
    return true;
  }

  /// Finds photos that moved, came, went or finished loading, and queues their tiles.
  bool _syncPhotos(List<BoardExtra> extras, Map<String, ui.Image> images) {
    final next = <_PhotoKey>[
      for (final e in extras)
        if (e.kind == ExtraKind.photo) _PhotoKey(e, images[e.path], _unit),
    ];
    final old = _photos;
    var same = old.length == next.length;
    for (var i = 0; same && i < next.length; i++) {
      same = old[i].sameAs(next[i]);
    }
    if (same) return false;
    _photos = next;
    // Photos overlap rarely; any change rebuilds the tiles under every old and new photo.
    for (final key in <_PhotoKey>[...old, ...next]) {
      _tilesTouching(key.box).forEach(_queueTile);
    }
    return true;
  }

  /// Puts a tile in the rebuild queue once.
  void _queueTile(_Tile tile) {
    if (tile.dirty) return;
    tile.dirty = true;
    _queue.add(tile);
    queuedEver++;
  }

  /// A line's painted area in logical pixels, kept until the line goes away.
  Rect _boundsOf(InkStroke line) => _bounds.putIfAbsent(
    line,
    () => line.fullPath(Size(_unit, _unit)).getBounds().inflate(1),
  );

  /// The tiles a rectangle (logical pixels) overlaps.
  Iterable<_Tile> _tilesTouching(Rect box) =>
      _tiles.where((t) => t.rect.overlaps(box));

  /// Tiles with no image at all (a new board or size) are drawn now, so the first frame is
  /// complete; only tiles that already show something wait in the queue.
  void _buildMissing() {
    for (final tile in _tiles) {
      if (tile.image == null) _rebuild(tile);
    }
  }

  /// Asks for one round of rebuilds after the next frame, if tiles wait.
  void _askPump() {
    if (_pumpAsked || _queue.isEmpty || _disposed) return;
    _pumpAsked = true;
    _nextFrame(_pump);
  }

  /// Draws up to [rebuildsPerFrame] queued tiles again and asks for the next round.
  void _pump() {
    _pumpAsked = false;
    if (_disposed || _queue.isEmpty) return;
    for (var i = 0; i < rebuildsPerFrame && _queue.isNotEmpty; i++) {
      _rebuild(_queue.first);
    }
    notifyListeners();
    _askPump();
  }

  /// Draws [tile] again from its photos and lines.
  void _rebuild(_Tile tile) {
    if (tile.dirty) {
      tile.dirty = false;
      _queue.remove(tile);
    }
    tile.onTop = 0;
    rebuilds++;
    _replaceImage(tile, (canvas) {
      _paintPhotos(canvas, tile.rect);
      _paintLines(canvas, _linesIn(tile.rect));
    });
  }

  /// Draws one new line on top of the tile's image.
  void _addOnTop(_Tile tile, InkStroke line) {
    tile.onTop++;
    _replaceImage(
      tile,
      (canvas) => _paintLines(canvas, <InkStroke>[line]),
      base: tile.image,
    );
  }

  /// Gives [tile] a new image: [base] (if any) and then what [draw] paints in logical pixels.
  /// The Dart handle of the old image is freed, but a new picture that draws it keeps it alive,
  /// so on-top images form a chain; [maxOnTop] bounds it.
  void _replaceImage(
    _Tile tile,
    void Function(Canvas canvas) draw, {
    ui.Image? base,
  }) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    if (base != null) canvas.drawImage(base, Offset.zero, Paint());
    canvas
      ..scale(_ratio)
      ..translate(-tile.rect.left, -tile.rect.top);
    draw(canvas);
    final picture = recorder.endRecording();
    final width = math.max(1, (tile.rect.width * _ratio).ceil());
    final height = math.max(1, (tile.rect.height * _ratio).ceil());
    final image = picture.toImageSync(width, height);
    picture.dispose();
    tile.image?.dispose();
    tile.image = image;
    builds++;
  }

  /// The lines that overlap [rect], in paint order.
  List<InkStroke> _linesIn(Rect rect) => <InkStroke>[
    for (final line in _lines)
      if (_boundsOf(line).overlaps(rect)) line,
  ];

  /// Paints the photos that overlap [rect], in order.
  void _paintPhotos(Canvas canvas, Rect rect) {
    for (final photo in _photos) {
      if (photo.box.overlaps(rect)) {
        paintPhoto(canvas, photo.extra, photo.image, _unit);
      }
    }
  }

  /// Fills each line's outline in its color.
  void _paintLines(Canvas canvas, List<InkStroke> lines) {
    final size = Size(_unit, _unit);
    for (final line in lines) {
      canvas.drawPath(line.fullPath(size), Paint()..color = line.style.color);
    }
  }

  /// Paints every tile image, with the canvas at the board's top-left corner in logical pixels.
  void paint(Canvas canvas) {
    for (final tile in _tiles) {
      final image = tile.image;
      if (image == null) continue;
      canvas
        ..save()
        ..translate(tile.rect.left, tile.rect.top)
        ..scale(1 / _ratio)
        ..drawImage(image, Offset.zero, Paint())
        ..restore();
    }
  }

  /// Frees every tile image.
  @override
  void dispose() {
    _disposed = true;
    for (final tile in _tiles) {
      tile.image?.dispose();
    }
    _tiles = <_Tile>[];
    _queue.clear();
    super.dispose();
  }
}

/// True if both lists hold the same objects in the same order.
bool _sameList(List<Object> a, List<Object> b) =>
    a.length == b.length && _samePrefix(a, b);

/// True if [b] starts with every object of [a], in order.
bool _samePrefix(List<Object> a, List<Object> b) {
  for (var i = 0; i < a.length; i++) {
    if (!identical(a[i], b[i])) return false;
  }
  return true;
}
