// Draws the app icon with the app's own line code and writes it for Android, Windows and iOS.
// Owns icon files only. Run by hand after a design change:
//   flutter test tool/make_icons_test.dart
// It lives in tool/, not test/, so normal test runs do not rewrite the icons.

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:loudlines/design/tokens.dart';
import 'package:loudlines/line/ink_stroke.dart';
import 'package:loudlines/line/line_style.dart';

/// The brush and fine liner at icon scale (the board styles are for a phone width).
const LineStyle iconBrush = LineStyle(
  name: 'icon brush',
  color: Ink.red,
  size: 120,
  thinning: 0.4,
  streamline: 0.4,
  taperStart: 120,
  taperEnd: 220,
);
const LineStyle iconLiner = LineStyle(
  name: 'icon liner',
  color: Ink.blue,
  size: 38,
  thinning: 0.1,
  streamline: 0.6,
  taperStart: 0,
  taperEnd: 0,
);

/// Paints the icon at [px] pixels: paper, one loud brush arch, one open fine loop over it.
/// Both stay inside the middle 66%, so round and squircle launcher masks cut nothing.
Future<Uint8List> renderIcon(int px, {bool foregroundOnly = false}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final scale = px / 1024;
  canvas.scale(scale);
  if (foregroundOnly) {
    // Android adaptive icon foreground: a 108 dp layer whose middle 72 dp shows,
    // so the art is shrunk to that middle and the background stays clear.
    canvas.translate(1024 * 18 / 108, 1024 * 18 / 108);
    canvas.scale(72 / 108);
  } else {
    canvas.drawRect(
      const ui.Rect.fromLTWH(0, 0, 1024, 1024),
      ui.Paint()..color = Ink.paper,
    );
  }
  const unit = ui.Size(1024, 1024);

  final arch = InkStroke(style: iconBrush, author: 'icon');
  for (var i = 0; i <= 160; i++) {
    final t = i / 160;
    arch.add(
      InkPoint(0.25 + 0.5 * t, 0.74 - 0.44 * math.sin(t * math.pi), i * 8),
    );
  }
  final loop = InkStroke(style: iconLiner, author: 'icon');
  for (var i = 0; i <= 120; i++) {
    final t = i / 120;
    final a = t * math.pi * 1.6 + 3.3;
    loop.add(
      InkPoint(0.6 + 0.12 * math.cos(a), 0.44 + 0.12 * math.sin(a), i * 10),
    );
  }
  canvas.drawPath(arch.fullPath(unit), ui.Paint()..color = Ink.red);
  canvas.drawPath(loop.fullPath(unit), ui.Paint()..color = Ink.blue);

  final image = await recorder.endRecording().toImage(px, px);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

/// Packs PNG images into one .ico file (Windows accepts PNG data inside .ico).
Uint8List buildIco(Map<int, Uint8List> pngs) {
  final header = BytesBuilder()
    ..add(_u16(0))
    ..add(_u16(1))
    ..add(_u16(pngs.length));
  final entries = BytesBuilder();
  final data = BytesBuilder();
  var offset = 6 + 16 * pngs.length;
  pngs.forEach((size, png) {
    entries
      ..addByte(size >= 256 ? 0 : size)
      ..addByte(size >= 256 ? 0 : size)
      ..addByte(0)
      ..addByte(0)
      ..add(_u16(1))
      ..add(_u16(32))
      ..add(_u32(png.length))
      ..add(_u32(offset));
    data.add(png);
    offset += png.length;
  });
  return (BytesBuilder()
        ..add(header.takeBytes())
        ..add(entries.takeBytes())
        ..add(data.takeBytes()))
      .takeBytes();
}

/// Two bytes, little end first, as the .ico format wants.
List<int> _u16(int v) => <int>[v & 0xff, (v >> 8) & 0xff];

/// Four bytes, little end first.
List<int> _u32(int v) => <int>[
  v & 0xff,
  (v >> 8) & 0xff,
  (v >> 16) & 0xff,
  (v >> 24) & 0xff,
];

void main() {
  testWidgets('write app icons', (tester) async {
    await tester.runAsync(() async {
      const android = <String, int>{
        'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192, //
      };
      for (final e in android.entries) {
        File('android/app/src/main/res/mipmap-${e.key}/ic_launcher.png')
            .writeAsBytesSync(await renderIcon(e.value));
      }

      // Adaptive icon foreground for Android 8 and later (108 dp per density).
      const foreground = <String, int>{
        'mdpi': 108,
        'hdpi': 162,
        'xhdpi': 216,
        'xxhdpi': 324,
        'xxxhdpi': 432,
      };
      for (final e in foreground.entries) {
        File(
          'android/app/src/main/res/mipmap-${e.key}/ic_launcher_foreground.png',
        ).writeAsBytesSync(await renderIcon(e.value, foregroundOnly: true));
      }

      final ico = <int, Uint8List>{
        for (final s in <int>[16, 24, 32, 48, 64, 256]) s: await renderIcon(s),
      };
      File('windows/runner/resources/app_icon.ico')
          .writeAsBytesSync(buildIco(ico));

      // iOS file names say the size: Icon-App-60x60@3x.png is 180 px.
      final iosDir = Directory('ios/Runner/Assets.xcassets/AppIcon.appiconset');
      final name = RegExp(r'Icon-App-([\d.]+)x[\d.]+@(\d)x\.png$');
      for (final f in iosDir.listSync().whereType<File>()) {
        final m = name.firstMatch(f.path.replaceAll('\\', '/'));
        if (m == null) continue;
        final px = (double.parse(m.group(1)!) * int.parse(m.group(2)!)).round();
        f.writeAsBytesSync(await renderIcon(px));
      }
      File('../../docs/evidence/phase-2/app-icon-512.png')
          .writeAsBytesSync(await renderIcon(512));
    });
  });
}
