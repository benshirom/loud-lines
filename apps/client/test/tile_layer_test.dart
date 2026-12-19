// Tests for the tiled baked layer: only touched tiles are rebuilt, and the board is right at once.
// Owns checks of TileLayer's change detection, rebuild counts and painted pixels.
// Run with the other app tests (flutter test).

import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loudlines/board/board_extra.dart';
import 'package:loudlines/board/tile_layer.dart';
import 'package:loudlines/line/ink_stroke.dart';
import 'package:loudlines/line/line_style.dart';

const double unit = 400;

/// A short straight marker line from (x1, y1) to (x2, y2) in board widths.
InkStroke line(double x1, double y1, double x2, double y2, {Color? color}) {
  final style = color == null
      ? LineStyles.marker
      : LineStyles.marker.withColor(color);
  final stroke = InkStroke(style: style, author: 'me');
  for (var i = 0; i <= 20; i++) {
    final t = i / 20;
    stroke.add(InkPoint(x1 + (x2 - x1) * t, y1 + (y2 - y1) * t, i * 16));
  }
  return stroke;
}

/// Hands [lines] to [tiles] at a fixed size.
void sync(
  TileLayer tiles,
  List<InkStroke> lines, {
  List<BoardExtra> extras = const <BoardExtra>[],
  Map<String, ui.Image> photos = const <String, ui.Image>{},
  double size = unit,
}) => tiles.sync(
  lines: lines,
  extras: extras,
  photoImages: photos,
  unit: size,
  ratio: 1,
  height: 1.6,
);

/// Paints the layer into an image and returns the RGBA bytes.
Future<(ByteData, int)> render(TileLayer tiles) async {
  final recorder = ui.PictureRecorder();
  tiles.paint(Canvas(recorder));
  final picture = recorder.endRecording();
  const width = unit ~/ 1;
  final image = await picture.toImage(width, (unit * 1.6).ceil());
  final bytes = (await image.toByteData())!;
  picture.dispose();
  image.dispose();
  return (bytes, width);
}

/// The alpha value at board position (x, y) in a rendered layer.
int alphaAt((ByteData, int) shot, double x, double y) {
  final (bytes, width) = shot;
  final px = (x * unit).round(), py = (y * unit).round();
  return bytes.getUint8((py * width + px) * 4 + 3);
}

/// A tile layer whose "next frame" is a plain timer, so tests need no frames.
TileLayer layer() => TileLayer(nextFrame: (callback) => Timer.run(callback));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'every tile gets an image, then nothing is rebuilt without a change',
    () async {
      final tiles = layer();
      final lines = [line(0.1, 0.1, 0.9, 0.1), line(0.1, 1.4, 0.2, 1.5)];
      sync(tiles, lines);
      await tiles.idle;
      expect(tiles.tileCount, 8 * 13);
      expect(tiles.queued, 0);
      final before = tiles.builds;
      sync(tiles, List.of(lines));
      await tiles.idle;
      expect(tiles.builds, before, reason: 'same lines, same tiles');
      tiles.dispose();
    },
  );

  test('a new line rebuilds only the tiles it crosses', () async {
    final tiles = layer();
    final lines = [line(0.1, 0.1, 0.9, 0.1)];
    sync(tiles, lines);
    await tiles.idle;
    final before = tiles.builds;
    // Inside one tile (0.125 x 0.125 board widths), drawn on top of its image at once.
    sync(tiles, [...lines, line(0.53, 1.03, 0.57, 1.07)]);
    expect(tiles.queued, 0);
    await tiles.idle;
    expect(tiles.builds - before, 1);
    tiles.dispose();
  });

  test('undo of an old line rebuilds only its tile, after the frame', () async {
    final tiles = layer();
    final old = line(0.03, 0.03, 0.09, 0.09, color: const Color(0xFFFF0000));
    final keep = line(0.6, 1.3, 0.9, 1.3);
    final lines = <InkStroke>[
      old,
      for (var i = 0; i < 50; i++)
        line(0.3, 0.3 + i * 0.01, 0.9, 0.3 + i * 0.01),
      keep,
    ];
    sync(tiles, lines);
    await tiles.idle;
    expect(alphaAt(await render(tiles), 0.06, 0.06), greaterThan(0));
    final before = tiles.builds;
    sync(tiles, lines.where((l) => l != old).toList());
    // Nothing is drawn again inside sync: the tile waits for the next frame.
    expect(tiles.queued, 1);
    expect(tiles.builds, before);
    await tiles.idle;
    expect(tiles.builds - before, 1, reason: 'one tile, not the whole board');
    final shot = await render(tiles);
    expect(alphaAt(shot, 0.06, 0.06), 0);
    expect(
      alphaAt(shot, 0.75, 1.3),
      greaterThan(0),
      reason: 'other lines stay',
    );
    tiles.dispose();
  });

  test(
    'an erase that splits a line in the middle of the list repaints in order',
    () async {
      final tiles = layer();
      final under = line(0.1, 0.5, 0.9, 0.5);
      final over = line(0.5, 0.4, 0.5, 0.6, color: const Color(0xFF0000FF));
      sync(tiles, [under, over]);
      await tiles.idle;
      final left = line(0.1, 0.5, 0.3, 0.5);
      final right = line(0.7, 0.5, 0.9, 0.5);
      sync(tiles, [left, right, over]);
      await tiles.idle;
      final shot = await render(tiles);
      expect(alphaAt(shot, 0.2, 0.5), greaterThan(0));
      expect(alphaAt(shot, 0.4, 0.5), 0, reason: 'the erased middle is gone');
      expect(alphaAt(shot, 0.5, 0.45), greaterThan(0));
      tiles.dispose();
    },
  );

  test('two lines that swap order redraw only the tiles under them', () async {
    final tiles = layer();
    final red = line(0.51, 1.06, 0.62, 1.06, color: const Color(0xFFFF0000));
    final blue = line(0.56, 1.01, 0.56, 1.12, color: const Color(0xFF0000FF));
    final far = line(0.1, 0.1, 0.9, 0.1);
    sync(tiles, [far, red, blue]);
    await tiles.idle;
    // Blue is on top where they cross.
    final (before, width) = await render(tiles);
    final cross = ((1.06 * unit).round() * width + (0.56 * unit).round()) * 4;
    expect(before.getUint8(cross + 2), greaterThan(before.getUint8(cross)));
    sync(tiles, [far, blue, red]);
    expect(
      tiles.queued,
      inInclusiveRange(1, 8),
      reason: 'not the whole board of 104 (review m2)',
    );
    await tiles.idle;
    final (after, _) = await render(tiles);
    expect(
      after.getUint8(cross),
      greaterThan(after.getUint8(cross + 2)),
      reason: 'red on top now',
    );
    tiles.dispose();
  });

  test('a clear or another board shows the new lines at once, with no old tiles left', () async {
    final tiles = layer();
    sync(tiles, [
      for (var i = 0; i < 30; i++)
        line(0.05, 0.05 + i * 0.05, 0.95, 0.05 + i * 0.05),
    ]);
    await tiles.idle;
    sync(tiles, [line(0.5, 0.3, 0.6, 0.3)]);
    expect(tiles.queued, 0, reason: 'nothing waits (review m3)');
    final shot = await render(tiles);
    expect(alphaAt(shot, 0.2, 0.05), 0, reason: 'old board gone at once');
    expect(
      alphaAt(shot, 0.55, 0.3),
      greaterThan(0),
      reason: 'new board shown at once',
    );
    sync(tiles, const <InkStroke>[]);
    expect(tiles.queued, 0);
    expect(
      alphaAt(await render(tiles), 0.55, 0.3),
      0,
      reason: 'clear shows at once',
    );
    tiles.dispose();
  });

  test(
    'a board that opens with many lines at once is drawn whole in that sync',
    () async {
      final tiles = layer();
      sync(tiles, const <InkStroke>[]);
      await tiles.idle;
      final lines = [
        for (var i = 0; i < 300; i++)
          line(0.05, 0.05 + (i % 30) * 0.05, 0.95, 0.05 + (i % 30) * 0.05),
      ];
      sync(tiles, lines);
      expect(tiles.queued, 0, reason: 'nothing left half drawn');
      expect(alphaAt(await render(tiles), 0.5, 1.45), greaterThan(0));
      tiles.dispose();
    },
  );

  test('the same line twice in the list does not break the tiles', () async {
    final tiles = layer();
    final a = line(0.1, 0.1, 0.4, 0.1);
    final b = line(0.1, 0.3, 0.4, 0.3);
    sync(tiles, [a, b]);
    await tiles.idle;
    sync(tiles, [b, a, a]);
    await tiles.idle;
    final shot = await render(tiles);
    expect(alphaAt(shot, 0.2, 0.1), greaterThan(0));
    expect(alphaAt(shot, 0.2, 0.3), greaterThan(0));
    tiles.dispose();
  });

  test('lines piled on one tile are drawn on top, and the tile is redrawn now and then', () async {
    final tiles = layer();
    final lines = <InkStroke>[line(0.1, 0.1, 0.9, 0.1)];
    sync(tiles, lines);
    await tiles.idle;
    final before = tiles.rebuilds;
    for (var i = 0; i < 100; i++) {
      lines.add(line(0.53, 1.03, 0.57, 1.07, color: Color(0xFF000000 + i)));
      sync(tiles, List.of(lines));
      await tiles.idle;
    }
    // Each image drawn on top keeps the one under it alive, so the chain must be cut.
    expect(
      tiles.rebuilds - before,
      greaterThanOrEqualTo(100 ~/ (maxOnTop + 1)),
    );
    expect(
      alphaAt(await render(tiles), 0.55, 1.05),
      greaterThan(0),
      reason: 'lines on top show',
    );
    tiles.dispose();
  });

  test('a new size throws the old tiles away and builds all again', () async {
    final tiles = layer();
    final lines = [line(0.1, 0.1, 0.9, 1.5)];
    sync(tiles, lines);
    await tiles.idle;
    final before = tiles.builds;
    sync(tiles, lines, size: 300);
    // A new size has no images to show, so every tile is drawn at once.
    expect(tiles.queued, 0);
    expect(tiles.builds - before, 8 * 13);
    tiles.dispose();
  });

  test('a photo that finishes loading rebuilds the tiles under it', () async {
    final tiles = layer();
    final photo = BoardExtra.photo(
      id: 'p1',
      author: 'me',
      path: 'b/p1.png',
      x: 0.02,
      y: 0.02,
      w: 0.08,
      h: 0.08,
    );
    sync(tiles, const <InkStroke>[], extras: [photo]);
    await tiles.idle;
    final before = tiles.builds;
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawColor(const Color(0xFF00FF00), BlendMode.src);
    final picture = recorder.endRecording();
    final image = await picture.toImage(10, 10);
    sync(
      tiles,
      const <InkStroke>[],
      extras: [photo],
      photos: {'b/p1.png': image},
    );
    await tiles.idle;
    expect(tiles.builds - before, 1);
    tiles.dispose();
    image.dispose();
    picture.dispose();
  });

  test('a pen line has a thinner base width than a finger line', () {
    final finger = LineStyles.brush.options(isComplete: true);
    final pen = LineStyles.brush.options(isComplete: true, realPressure: true);
    expect(pen.size, LineStyles.brush.size * penSizeShare);
    expect(pen.size, lessThan(finger.size));
  });
}
