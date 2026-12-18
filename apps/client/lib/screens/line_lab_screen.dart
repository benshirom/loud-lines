// The line lab: one pad per line personality, to feel how each line looks and arrives.
// Owns the Phase 2 line prototype; tuning values live in line_style.dart.
// Used by app.dart, opened from the board menu.

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../design/components.dart';
import '../design/icons.dart';
import '../board/board_view.dart';
import '../design/tokens.dart';
import '../design/type.dart';
import '../l10n/strings.dart';
import '../line/ink_stroke.dart';
import '../line/line_style.dart';

/// The lab page: a pad for brush, fine liner and marker.
class LineLabScreen extends StatefulWidget {
  const LineLabScreen({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  State<LineLabScreen> createState() => _LineLabScreenState();
}

/// Holds a replay counter; a new value rebuilds the pads and plays them again.
class _LineLabScreenState extends State<LineLabScreen> {
  int _replay = 0;

  /// Builds the header and the three pads.
  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    final names = <String>[
      strings.styleBrush,
      strings.styleFineLiner,
      strings.styleMarker,
    ];
    return ColoredBox(
      color: Ink.paper,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(Space.m),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        strings.lineLabTitle,
                        style: TextStyles.title,
                      ),
                    ),
                  ),
                  ToolButton(
                    icon: SignIcon.replay,
                    label: strings.replay,
                    onTap: () => setState(() => _replay++),
                  ),
                  ToolButton(
                    icon: SignIcon.close,
                    label: strings.close,
                    onTap: widget.onClose,
                  ),
                ],
              ),
              Text(strings.lineLabHint, style: TextStyles.body),
              const SizedBox(height: Space.s),
              for (var i = 0; i < LineStyles.all.length; i++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: Space.s),
                    child: _LabPad(
                      key: ValueKey<String>(
                        '${LineStyles.all[i].name}-$_replay',
                      ),
                      style: LineStyles.all[i],
                      name: names[i],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One pad: plays a sample line in, then lets the person draw with that style.
class _LabPad extends StatefulWidget {
  const _LabPad({super.key, required this.style, required this.name});

  final LineStyle style;
  final String name;

  @override
  State<_LabPad> createState() => _LabPadState();
}

/// Holds the sample's play-in, the person's lines on this pad, and the pad frame.
class _LabPadState extends State<_LabPad> with SingleTickerProviderStateMixin {
  late final InkStroke _sample = _sampleLine(widget.style);
  late final AnimationController _play = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _sample.durationMs),
  );
  final List<InkStroke> _lines = <InkStroke>[];
  InkStroke? _live;
  DateTime? _liveStart;
  BoardFrame _frame = const BoardFrame(1, Offset.zero, height: _padHeight);
  int? _pointer;

  /// Plays the sample in, or shows it whole when the system asks for reduced motion.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_play.isAnimating || _play.isCompleted) return;
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduced) {
      _play.value = 1;
    } else {
      _play.forward();
    }
  }

  /// Frees the play-in controller.
  @override
  void dispose() {
    _play.dispose();
    super.dispose();
  }

  /// Builds the bordered pad with the style name in its top start corner.
  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: Ink.black, width: Sizes.border),
      ),
      child: ClipRect(
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  _frame = BoardFrame.fit(
                    constraints.biggest,
                    height: _padHeight,
                  );
                  return Semantics(
                    label: widget.name,
                    child: Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: _down,
                      onPointerMove: _move,
                      onPointerUp: _up,
                      onPointerCancel: _up,
                      child: AnimatedBuilder(
                        animation: _play,
                        builder: (context, _) => CustomPaint(
                          size: Size.infinite,
                          painter: _PadPainter(
                            sample: _sample,
                            sampleMs: (_play.value * _sample.durationMs)
                                .round(),
                            lines: _lines,
                            live: _live,
                            frame: _frame,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            PositionedDirectional(
              top: 0,
              start: 0,
              child: ExcludeSemantics(child: SignTag(text: widget.name)),
            ),
          ],
        ),
      ),
    );
  }

  /// Starts a line for the first pointer only, and only inside the pad frame.
  void _down(PointerDownEvent e) {
    if (_pointer != null || !_frame.contains(e.localPosition)) return;
    _pointer = e.pointer;
    _liveStart = DateTime.now();
    final (x, y) = _frame.toBoard(e.localPosition);
    setState(
      () =>
          _live = InkStroke(style: widget.style, author: 'me')
            ..add(InkPoint(x, y, 0)),
    );
  }

  /// Adds a point to the line of the pointer that started it.
  void _move(PointerMoveEvent e) {
    final line = _live;
    if (line == null || e.pointer != _pointer) return;
    final ms = DateTime.now().difference(_liveStart!).inMilliseconds;
    final (x, y) = _frame.toBoard(e.localPosition, clampInside: true);
    setState(() => line.add(InkPoint(x, y, ms)));
  }

  /// Finishes the line when its pointer lifts.
  void _up(PointerEvent e) {
    final line = _live;
    if (line == null || e.pointer != _pointer) return;
    _pointer = null;
    setState(() {
      _lines.add(line);
      _live = null;
    });
  }
}

/// Paints the sample (partly arrived) and the person's own lines on one pad.
class _PadPainter extends CustomPainter {
  _PadPainter({
    required this.sample,
    required this.sampleMs,
    required this.lines,
    required this.live,
    required this.frame,
  });

  final InkStroke sample;
  final int sampleMs;
  final List<InkStroke> lines;
  final InkStroke? live;
  final BoardFrame frame;

  /// Paints all lines inside the pad frame, so wide pads show the same picture.
  @override
  void paint(Canvas canvas, Size widgetSize) {
    canvas.translate(frame.origin.dx, frame.origin.dy);
    final size = frame.size;
    final paint = Paint()..color = sample.style.color;
    canvas.drawPath(sample.partialPath(size, sampleMs), paint);
    for (final line in lines) {
      canvas.drawPath(line.fullPath(size), paint);
    }
    final current = live;
    if (current != null) {
      canvas.drawPath(current.fullPath(size, isComplete: false), paint);
    }
  }

  @override
  bool shouldRepaint(_PadPainter old) => true;
}

/// The pad's shape: 1 pad width wide, this many pad widths tall.
const double _padHeight = 0.4;

/// A wave across the pad, sped up and slowed down like a real hand, so thinning
/// and taper show. Its pace comes from the style, so each line moves in its own way.
InkStroke _sampleLine(LineStyle style) {
  final line = InkStroke(style: style, author: 'sample');
  var ms = 0;
  for (var i = 0; i <= 50; i++) {
    final t = i / 50;
    line.add(
      InkPoint(0.12 + 0.76 * t, 0.2 + 0.1 * math.sin(t * math.pi * 3), ms),
    );
    // Fast in the middle, slow at both ends.
    ms += ((10 + 20 * (1 - math.sin(t * math.pi))) * style.pace).round();
  }
  return line;
}
