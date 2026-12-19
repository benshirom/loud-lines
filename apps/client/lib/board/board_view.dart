// The drawing surface: takes pointer input, plays in the friend's line (demo) or paints friends'
// live lines (synced), and paints all lines.
// Owns input handling, the play-in ticker, the board edge and painting; state lives in BoardModel.
// Finished lines and photos come from the tiled baked layer (tile_layer.dart, decision 0014).
// Used by board_screen.dart and the PERF board benchmark.

import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../design/components.dart';
import '../design/tokens.dart';
import '../l10n/strings.dart';
import '../l10n/strings_people.dart';
import '../line/ink_stroke.dart';
import 'board_extra.dart';
import 'board_model.dart';
import 'tile_layer.dart';

/// The pressure stored for every point of a mouse line: a medium pen press. It travels with the
/// line, so friends see the same thin line.
const double mousePressure = 0.5;

/// The smallest board width, in logical pixels, that gets baked tiles.
const double minTileBoardWidth = 50;

/// The board surface with its own play-in ticker.
class BoardView extends StatefulWidget {
  const BoardView({super.key, required this.model, this.empty});

  final BoardModel model;

  /// Shown in the middle while the board is empty.
  final Widget? empty;

  @override
  State<BoardView> createState() => _BoardViewState();
}

/// Holds the ticker, the pointer that is drawing, and where the board sits.
class _BoardViewState extends State<BoardView>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_onTick);
  Duration _last = Duration.zero;
  int? _pointer;
  BoardFrame _frame = const BoardFrame(1, Offset.zero);
  double _pixelRatio = 1;
  final TileLayer _tiles = TileLayer();

  /// Starts the play-in ticker, and restarts it whenever new friend lines are queued.
  @override
  void initState() {
    super.initState();
    widget.model.addListener(_onModel);
    _wake();
  }

  /// Follows a new model when the screen swaps it.
  @override
  void didUpdateWidget(BoardView old) {
    super.didUpdateWidget(old);
    if (identical(old.model, widget.model)) return;
    old.model.removeListener(_onModel);
    widget.model.addListener(_onModel);
    _onModel();
  }

  /// Stops listening and frees the ticker and the tile images.
  @override
  void dispose() {
    widget.model.removeListener(_onModel);
    _ticker.dispose();
    _tiles.dispose();
    super.dispose();
  }

  /// The model changed: wake the ticker and bring the tiles up to date.
  void _onModel() {
    _wake();
    _syncTiles();
  }

  /// Hands the finished lines and photos to the tile layer, which rebuilds only what changed.
  void _syncTiles() {
    // No tiles for a board that is not laid out yet or is tiny (a minimized window): every
    // line would cross every tile and the work would be wasted (review m1).
    if (_frame.unit < minTileBoardWidth) return;
    final model = widget.model;
    _tiles.sync(
      lines: model.finished,
      extras: model.extras,
      photoImages: model.photoImages,
      unit: _frame.unit,
      ratio: _pixelRatio,
      height: _frame.height,
    );
  }

  /// Moves the friend's line forward; with reduced motion it lands at once.
  /// The ticker stops when nothing plays, so an idle board costs no frames.
  void _onTick(Duration now) {
    final delta = (now - _last).inMilliseconds;
    _last = now;
    final instant = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (!widget.model.tickFriend(delta, instant: instant)) _ticker.stop();
  }

  /// Starts the ticker if friend lines wait and it is not running.
  void _wake() {
    final model = widget.model;
    final waiting = model.friendWaiting || model.friendIsDrawing;
    if (waiting && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  /// Starts a line, but only for one pointer, only inside the board, and
  /// only with a finger, pen or the main mouse button.
  void _onDown(PointerDownEvent e) {
    if (_pointer != null) return;
    if (e.kind == PointerDeviceKind.mouse && e.buttons != kPrimaryButton) {
      return;
    }
    if (!_frame.contains(e.localPosition)) return;
    _pointer = e.pointer;
    final (x, y) = _frame.toBoard(e.localPosition);
    widget.model.down(x, y, pressure: _penPressure(e));
  }

  /// Continues the line; a finger that leaves the board draws along its edge.
  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final (x, y) = _frame.toBoard(e.localPosition, clampInside: true);
    widget.model.move(x, y, pressure: _penPressure(e));
  }

  /// The real pressure of a pen (S Pen, Windows pen) from 0 to 1. A mouse gets an even
  /// [mousePressure], so its line has the pen's thinner, steady width (Ben's Windows check:
  /// speed-based mouse lines were too thick). Null for a finger, whose width comes from speed.
  double? _penPressure(PointerEvent e) {
    if (e.kind == PointerDeviceKind.mouse) return mousePressure;
    if (e.kind != PointerDeviceKind.stylus &&
        e.kind != PointerDeviceKind.invertedStylus) {
      return null;
    }
    final range = e.pressureMax - e.pressureMin;
    if (range <= 0) return null;
    return ((e.pressure - e.pressureMin) / range).clamp(0.0, 1.0);
  }

  /// Ends the line when its pointer lifts or is cancelled.
  void _onEnd(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    widget.model.up();
  }

  /// Builds the surface: the painted board edge, the lines and the drawing tag.
  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    _pixelRatio = MediaQuery.devicePixelRatioOf(context);
    return Semantics(
      label: strings.board,
      container: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          _frame = BoardFrame.fit(constraints.biggest);
          _syncTiles();
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _onDown,
            onPointerMove: _onMove,
            onPointerUp: _onEnd,
            onPointerCancel: _onEnd,
            child: ListenableBuilder(
              listenable: widget.model,
              builder: (context, _) => Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  if (widget.model.isEmpty && widget.empty != null)
                    Center(child: widget.empty),
                  // The baked layer repaints only when the tiles change, never per finger move.
                  RepaintBoundary(
                    child: CustomPaint(
                      painter: _BasePainter(_tiles, widget.model, _frame),
                    ),
                  ),
                  RepaintBoundary(
                    child: CustomPaint(
                      painter: _LivePainter(widget.model, _frame),
                    ),
                  ),
                  ..._drawingTag(strings, constraints.biggest),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// Who is drawing: the demo friend's name, or in synced mode the real person's name from the
  /// members list ("someone" until it is known).
  String _drawingName(Strings strings) {
    final model = widget.model;
    if (!model.synced) return strings.friendName;
    final id = model.drawingFriendId;
    return (id == null ? null : model.nameOf(id)) ?? strings.someone;
  }

  /// The "Omer is drawing" tag beside the friend's pen. Near the end edge it
  /// flips to the other side of the pen, and it never grows past the board.
  /// Screen readers hear it as a live region.
  List<Widget> _drawingTag(Strings strings, Size size) {
    if (!widget.model.friendIsDrawing) return const <Widget>[];
    final boardTip = widget.model.friendTip;
    if (boardTip == null) return const <Widget>[];
    final name = _drawingName(strings);
    final tip = _frame.toWidget(boardTip);
    const gap = 14.0;
    final top = math.max(0.0, math.min(tip.dy + gap, size.height - 40));
    final onLeft = tip.dx > size.width / 2;
    final tag = Semantics(
      liveRegion: true,
      label: strings.isDrawing(name),
      child: ExcludeSemantics(
        child: SignTag(
          text: strings.isDrawing(name),
          background: Ink.blue,
          foreground: Ink.white,
        ),
      ),
    );
    return <Widget>[
      Positioned(
        top: top,
        left: onLeft ? null : math.max(0.0, tip.dx + gap),
        right: onLeft ? math.max(0.0, size.width - tip.dx + gap) : null,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: math.max(
              0.0,
              onLeft ? tip.dx - gap : size.width - tip.dx - gap,
            ),
          ),
          child: tag,
        ),
      ),
    ];
  }
}

/// Paints a board text from its top-left corner at [unit] pixels per board width, wrapped at the
/// board's right edge. Hebrew text runs right to left inside its box. Also used for the widget image.
void paintBoardText(Canvas canvas, BoardExtra text, double unit) {
  final words = text.text!;
  final painter = TextPainter(
    text: TextSpan(
      text: words,
      style: TextStyle(
        fontFamily: 'Rubik',
        fontWeight: FontWeight.w500,
        fontSize: text.size! * unit,
        height: 1.2,
        color: Color(text.color!),
      ),
    ),
    textDirection: _directionOf(words),
  )..layout(maxWidth: math.max(1.0, (1 - text.x) * unit));
  painter.paint(canvas, Offset(text.x * unit, text.y * unit));
  painter.dispose();
}

/// Right to left when the first letter with a direction is Hebrew or Arabic.
TextDirection _directionOf(String text) {
  for (final rune in text.runes) {
    if (rune >= 0x0590 && rune <= 0x08FF) return TextDirection.rtl;
    final isLatin =
        (rune >= 0x41 && rune <= 0x5A) || (rune >= 0x61 && rune <= 0x7A);
    if (isLatin) return TextDirection.ltr;
  }
  return TextDirection.ltr;
}

/// Paints the baked layer (photos and finished lines, from the tiles), the texts over them,
/// and the board edge. Repaints when the tiles change, the texts change or the board moves.
class _BasePainter extends CustomPainter {
  _BasePainter(this.tiles, this.model, this.frame)
    : texts = <BoardExtra>[
        for (final extra in model.extras)
          if (extra.kind == ExtraKind.text) extra,
      ],
      super(repaint: tiles);

  final TileLayer tiles;
  final BoardModel model;
  final BoardFrame frame;

  /// The texts when this painter was made. Texts do not touch the tiles, so a text that came
  /// or went must repaint through [shouldRepaint] (review M1).
  final List<BoardExtra> texts;

  /// Paints the tiles and texts inside the board rectangle, then its painted edge.
  @override
  void paint(Canvas canvas, Size widgetSize) {
    final board = frame.rect;
    canvas.save();
    canvas.clipRect(board);
    canvas.translate(board.left, board.top);
    // Photos under the lines (inside the tiles), texts over them (decision 0013).
    // A board too small for tiles (see _syncTiles) would show old tiles of another size.
    if (frame.unit >= minTileBoardWidth) tiles.paint(canvas);
    for (final text in texts) {
      paintBoardText(canvas, text, frame.unit);
    }
    canvas.restore();
    // Only paint the edge where there is room around the board, so a phone
    // board that fills the width shows its edge only above and below.
    _paintEdge(canvas, board, widgetSize);
  }

  /// Draws the painted black edge on the sides of the board that have space.
  void _paintEdge(Canvas canvas, Rect board, Size widgetSize) {
    final paint = Paint()
      ..color = Ink.black
      ..strokeWidth = Sizes.border;
    // A gap smaller than this would put the edge right next to the header or
    // tool bar line and look like a double line, so no edge is drawn there.
    const minGap = 16.0;
    if (board.top > minGap) {
      canvas.drawLine(board.topLeft, board.topRight, paint);
    }
    if (widgetSize.height - board.bottom > minGap) {
      canvas.drawLine(board.bottomLeft, board.bottomRight, paint);
    }
    if (board.left > minGap) {
      canvas.drawLine(board.topLeft, board.bottomLeft, paint);
      canvas.drawLine(board.topRight, board.bottomRight, paint);
    }
  }

  /// A new model, other texts or a moved board repaints; the tiles repaint through [repaint].
  @override
  bool shouldRepaint(_BasePainter old) =>
      !identical(old.model, model) ||
      !identical(old.tiles, tiles) ||
      old.frame.unit != frame.unit ||
      old.frame.origin != frame.origin ||
      !_sameTexts(old.texts, texts);

  /// True if both lists hold the same text items in the same order.
  static bool _sameTexts(List<BoardExtra> a, List<BoardExtra> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i])) return false;
    }
    return true;
  }
}

/// Paints the lines that move: friends' lines still arriving, the demo friend's line with an
/// ink drop at its tip, and my own line under the finger.
class _LivePainter extends CustomPainter {
  _LivePainter(this.model, this.frame);

  final BoardModel model;
  final BoardFrame frame;

  /// Paints the moving lines inside the board rectangle.
  @override
  void paint(Canvas canvas, Size widgetSize) {
    final board = frame.rect;
    canvas.save();
    canvas.clipRect(board);
    canvas.translate(board.left, board.top);
    final size = frame.size;
    // Friends' lines still being drawn (synced mode): whole, as far as they arrived.
    for (final line in model.friendsLive) {
      _fill(canvas, line.fullPath(size, isComplete: false), line);
    }
    final arriving = model.arriving;
    if (arriving != null) {
      _fill(canvas, arriving.partialPath(size, model.arrivingMs), arriving);
      final tip = arriving.tipAt(size, model.arrivingMs);
      if (tip != null) {
        // The ink drop: a dot a bit wider than the line, so the eye finds the friend's pen.
        canvas.drawCircle(
          tip,
          arriving.style.size * 0.9 + 3,
          Paint()..color = arriving.style.color,
        );
      }
    }
    final live = model.live;
    if (live != null) {
      _fill(canvas, live.fullPath(size, isComplete: false), live);
    }
    canvas.restore();
  }

  /// Fills one line outline in its own color.
  void _fill(Canvas canvas, Path path, InkStroke line) {
    canvas.drawPath(path, Paint()..color = line.style.color);
  }

  // The model notifies through ListenableBuilder, which builds a new painter.
  @override
  bool shouldRepaint(_LivePainter old) => true;
}

/// Where the board sits inside the widget: one board width in pixels, and the
/// top-left corner. The board keeps its shape (1 x [height]) and is
/// centered, with a small margin when there is spare room.
class BoardFrame {
  const BoardFrame(this.unit, this.origin, {this.height = boardHeight});

  /// Fits the largest board of shape 1 x [height] into [size] and centers it.
  factory BoardFrame.fit(Size size, {double height = boardHeight}) {
    final unit = math.max(1.0, math.min(size.width, size.height / height));
    return BoardFrame(
      unit,
      Offset((size.width - unit) / 2, (size.height - unit * height) / 2),
      height: height,
    );
  }

  final double unit;
  final Offset origin;

  /// The board's height in board widths.
  final double height;

  /// The size handed to line outlines; only its width is used for scale.
  Size get size => Size(unit, unit);

  /// The board rectangle inside the widget.
  Rect get rect => origin & Size(unit, unit * height);

  /// True if a widget position is on the board.
  bool contains(Offset p) => rect.contains(p);

  /// A widget position in board widths; with [clampInside] it is kept on the board.
  (double, double) toBoard(Offset p, {bool clampInside = false}) {
    var x = (p.dx - origin.dx) / unit;
    var y = (p.dy - origin.dy) / unit;
    if (clampInside) {
      x = x.clamp(0.0, 1.0);
      y = y.clamp(0.0, height);
    }
    return (x, y);
  }

  /// A board position (in board widths) as a widget position.
  Offset toWidget(Offset board) => origin + board * unit;
}
