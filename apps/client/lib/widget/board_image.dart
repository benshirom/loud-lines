// Paints one board page into a small PNG for the home screen widget (decision 0015).
// Owns the widget image size and what goes into it: paper, photos, lines and texts, no menus or live ink.
// Used by widget_publisher.dart; the same drawing calls as the board screen (paintPhoto, paintBoardText).

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../board/board_extra.dart';
import '../board/board_model.dart';
import '../board/board_view.dart';
import '../board/tile_layer.dart';
import '../design/tokens.dart';
import '../sync/board_op.dart';
import '../sync/page_state.dart';

/// The long side of the widget image in pixels. The board is 1 x [boardHeight], so 500 x 800.
const int widgetImageLongSide = 800;

/// Paints [items] (a page's visible items) as a PNG of the board's own shape.
/// [photos] are the decoded photos by storage path; a photo not decoded yet is shown as its frame.
Future<Uint8List> paintBoardPng(
  List<PageItem> items, {
  Map<String, ui.Image> photos = const <String, ui.Image>{},
  int longSide = widgetImageLongSide,
}) async {
  final width = (longSide / boardHeight).round();
  final unit = width.toDouble();
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, unit, longSide.toDouble()),
    Paint()..color = Ink.paper,
  );

  final extras = <BoardExtra>[];
  for (final item in items) {
    if (item.kind == OpKind.stroke) continue;
    final extra = BoardExtra.fromItem(item);
    if (extra != null) extras.add(extra);
  }
  // Same order as the board: photos under the lines, texts over them.
  for (final photo in extras.where((e) => e.kind == ExtraKind.photo)) {
    paintPhoto(
      canvas,
      photo,
      photo.path == null ? null : photos[photo.path],
      unit,
    );
  }
  final size = Size(unit, unit);
  for (final item in items) {
    if (item.kind != OpKind.stroke || item.points.isEmpty) continue;
    final line = strokeFromItem(item);
    canvas.drawPath(line.fullPath(size), Paint()..color = line.style.color);
  }
  for (final text in extras.where((e) => e.kind == ExtraKind.text)) {
    paintBoardText(canvas, text, unit);
  }

  final picture = recorder.endRecording();
  final image = await picture.toImage(width, longSide);
  picture.dispose();
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}
