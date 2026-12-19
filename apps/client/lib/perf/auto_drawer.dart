// Fake touch drawing for benchmarks: draws by itself with fake touch events, so runs repeat.
// Owns the fake finger: one pointer move per screen frame, like a real finger.
// Used by the board benchmark (board_perf_main.dart) and the S1 and S2 spikes.

import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';

/// Sends fake touch events into the app inside [area] (global logical pixels).
class AutoDrawer {
  AutoDrawer({required this.vsync, required this.area});

  final TickerProvider vsync;
  final Rect area;

  static const int _ticksPerStroke = 45;

  /// Draws continuous strokes for [total], then lifts the finger.
  /// Returns how many strokes it started, so the caller can check they all arrived.
  Future<int> run(Duration total) {
    final done = Completer<int>();
    var started = 0;
    final random = Random(2);
    var pointer = 1000;
    var tick = 0;
    var center = area.center;
    Offset? last;

    late final Ticker ticker;
    ticker = vsync.createTicker((elapsed) {
      final strokeTick = tick % _ticksPerStroke;
      if (elapsed >= total) {
        if (last != null) {
          _send(PointerUpEvent(pointer: pointer, position: last!));
        }
        ticker.dispose();
        done.complete(started);
        return;
      }
      if (strokeTick == 0) {
        pointer++;
        center = Offset(
          area.left + area.width * (0.3 + 0.4 * random.nextDouble()),
          area.top + area.height * (0.3 + 0.4 * random.nextDouble()),
        );
      }
      // A loop shape: changes direction often, like handwriting.
      // Sized from the board so it fits a narrow phone; clamped to stay on it,
      // because a touch outside the board would not start a stroke.
      final unit = area.shortestSide * 0.12;
      final angle = strokeTick / _ticksPerStroke * 2 * pi;
      final raw =
          center +
          Offset(
            cos(angle) * unit + angle * unit / 6,
            sin(2 * angle) * unit * 0.6,
          );
      final inside = area.deflate(2);
      final position = Offset(
        raw.dx.clamp(inside.left, inside.right),
        raw.dy.clamp(inside.top, inside.bottom),
      );
      if (strokeTick == 0) {
        _send(PointerDownEvent(pointer: pointer, position: position));
        started++;
      } else if (strokeTick == _ticksPerStroke - 1) {
        _send(PointerUpEvent(pointer: pointer, position: position));
      } else {
        _send(
          PointerMoveEvent(
            pointer: pointer,
            position: position,
            delta: position - (last ?? position),
          ),
        );
      }
      last = strokeTick == _ticksPerStroke - 1 ? null : position;
      tick++;
    });
    ticker.start();
    return done.future;
  }

  void _send(PointerEvent event) =>
      GestureBinding.instance.handlePointerEvent(event);
}
