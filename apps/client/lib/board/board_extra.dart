// A text or a photo on the board (operation kinds text and photo, decision 0011), with the box it
// takes in board space, so the eraser can hit it and the painter can place it.
// Owns the item fields and the box guess for texts; pure data, no painting.
// Used by board_model.dart and board_view.dart.

import 'dart:math' as math;
import 'dart:ui';

import '../sync/page_state.dart';

/// Text or photo.
enum ExtraKind { text, photo }

/// One text or photo. Coordinates are board space (x 0..1, y 0..1.6), [x], [y] the top-left corner.
class BoardExtra {
  const BoardExtra.text({
    required this.id,
    required this.author,
    required String this.text,
    required this.x,
    required this.y,
    required double this.size,
    required int this.color,
  }) : kind = ExtraKind.text,
       path = null,
       w = 0,
       h = 0;

  const BoardExtra.photo({
    required this.id,
    required this.author,
    required String this.path,
    required this.x,
    required this.y,
    required this.w,
    required this.h,
  }) : kind = ExtraKind.photo,
       text = null,
       size = null,
       color = null;

  final String id;
  final String author;
  final ExtraKind kind;
  final double x;
  final double y;

  /// Text only: the words, letter height in board widths, and the color (ARGB).
  final String? text;
  final double? size;
  final int? color;

  /// Photo only: the file in the board-files bucket, and width and height in board widths.
  final String? path;
  final double w;
  final double h;

  /// Reads a page item of kind text or photo; null for a line or a broken payload.
  static BoardExtra? fromItem(PageItem item) {
    final p = item.payload;
    double? num_(String key) => (p[key] as num?)?.toDouble();
    try {
      if (item.kind.name == 'text') {
        final text = p['text'] as String?;
        final x = num_('x'), y = num_('y'), size = num_('size');
        if (text == null || x == null || y == null || size == null) return null;
        return BoardExtra.text(
          id: item.id,
          author: item.authorId ?? '',
          text: text,
          x: x,
          y: y,
          size: size.clamp(0.02, 0.3),
          color: (p['color'] as num?)?.toInt() ?? 0xFF000000,
        );
      }
      if (item.kind.name == 'photo') {
        final path = p['path'] as String?;
        final x = num_('x'), y = num_('y'), w = num_('w'), h = num_('h');
        if (path == null || x == null || y == null || w == null || h == null) {
          return null;
        }
        return BoardExtra.photo(
          id: item.id,
          author: item.authorId ?? '',
          path: path,
          x: x,
          y: y,
          w: w.clamp(0.05, 1.0),
          h: h.clamp(0.05, 1.6),
        );
      }
    } on Object {
      return null; // a payload from a newer or broken app: not shown
    }
    return null;
  }

  /// Letters per line before a text wraps at the board's right edge (a guess: letters are about
  /// 0.55 of their height wide; the painter wraps at the same edge).
  int get _lettersPerLine =>
      math.max(1, ((1 - x).clamp(0.05, 1.0) / (0.55 * size!)).floor());

  /// The box the item takes, in board space. For a text it is a close guess of the painted box.
  Rect get box {
    if (kind == ExtraKind.photo) return Rect.fromLTWH(x, y, w, h);
    final letters = text!.length;
    final perLine = _lettersPerLine;
    final lines = math.max(1, (letters / perLine).ceil());
    final width = math.min(1 - x, 0.55 * size! * math.min(letters, perLine));
    return Rect.fromLTWH(x, y, math.max(width, size!), lines * 1.25 * size!);
  }

  /// True when the eraser's path from [a] to [b] comes within [reach] of the box.
  bool hitBy(Offset a, Offset b, double reach) {
    final r = box.inflate(reach);
    if (r.contains(a) || r.contains(b)) return true;
    // A fast eraser may jump over a small box: test points along the path.
    final steps = math.max(1, ((b - a).distance / (reach / 2)).ceil());
    for (var i = 1; i < steps; i++) {
      if (r.contains(Offset.lerp(a, b, i / steps)!)) return true;
    }
    return false;
  }
}
