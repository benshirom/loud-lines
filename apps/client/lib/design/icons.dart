// Own line icons for direction A, drawn with paths: no icon font, no Material icons.
// Owns the shapes of eraser, undo, pin and close; each is a thick black sign-painter line.
// Used by components.dart and the screens.

import 'package:flutter/widgets.dart';

import 'tokens.dart';

/// The icons the app has. Each one is drawn on a 24 by 24 grid.
enum SignIcon { eraser, eraseLine, undo, replay, pin, close }

/// Draws one [SignIcon] at [size], mirrored in right-to-left text when it points a way.
class SignIconView extends StatelessWidget {
  const SignIconView(
    this.icon, {
    super.key,
    this.size = 26,
    this.color = Ink.black,
  });

  final SignIcon icon;
  final double size;
  final Color color;

  /// Builds the icon; undo flips in Hebrew so its arrow points backwards there too.
  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    Widget view = CustomPaint(
      size: Size.square(size),
      painter: _IconPainter(icon, color),
    );
    if (rtl && icon == SignIcon.undo) {
      view = Transform.flip(flipX: true, child: view);
    }
    return ExcludeSemantics(child: view);
  }
}

/// Paints the path of one icon, scaled from the 24 grid to the given size.
class _IconPainter extends CustomPainter {
  _IconPainter(this.icon, this.color);

  final SignIcon icon;
  final Color color;

  /// Strokes the icon path with a thick, round sign-painter line.
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(_path(icon), paint);
  }

  /// The path of each icon on the 24 grid.
  static Path _path(SignIcon icon) {
    final p = Path();
    switch (icon) {
      case SignIcon.eraser:
        // A block eraser lying at a slant, with the band across its middle.
        p
          ..moveTo(3, 15)
          ..lineTo(12, 6)
          ..lineTo(19, 13)
          ..lineTo(10, 22)
          ..close()
          ..moveTo(7.5, 10.5)
          ..lineTo(14.5, 17.5)
          ..moveTo(14, 21)
          ..lineTo(21, 21);
      case SignIcon.undo:
        p
          ..moveTo(9, 6)
          ..lineTo(4, 11)
          ..lineTo(9, 16)
          ..moveTo(4, 11)
          ..lineTo(14, 11)
          ..arcToPoint(const Offset(14, 21), radius: const Radius.circular(5));
      case SignIcon.eraseLine:
        // A whole wavy line with a cross over it: the line goes, all of it.
        p
          ..moveTo(2, 14)
          ..cubicTo(6, 6, 10, 6, 12, 12)
          ..cubicTo(14, 18, 18, 18, 22, 10)
          ..moveTo(8, 5)
          ..lineTo(16, 19)
          ..moveTo(16, 5)
          ..lineTo(8, 19);
      case SignIcon.replay:
        // An open circle with an arrow head: play again.
        p
          ..addArc(
            Rect.fromCircle(center: const Offset(12, 13), radius: 7.5),
            -1.2,
            5.2,
          )
          ..moveTo(15, 3)
          ..lineTo(15.6, 7)
          ..lineTo(11.8, 8.2);
      case SignIcon.pin:
        p
          ..moveTo(12, 17)
          ..lineTo(12, 22)
          ..moveTo(5, 10)
          ..lineTo(12, 3)
          ..lineTo(19, 10)
          ..lineTo(16, 13)
          ..lineTo(16, 17)
          ..lineTo(8, 17)
          ..lineTo(8, 13)
          ..close();
      case SignIcon.close:
        p
          ..moveTo(5, 5)
          ..lineTo(19, 19)
          ..moveTo(19, 5)
          ..lineTo(5, 19);
    }
    return p;
  }

  @override
  bool shouldRepaint(_IconPainter old) =>
      old.icon != icon || old.color != color;
}
