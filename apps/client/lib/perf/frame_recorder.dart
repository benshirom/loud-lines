// Frame timing for benchmarks (PERF-1, PERF-3): collects engine frame timings and sums them up.
// Owns the collected FrameTiming list and the summary numbers.
// Used by the board benchmark (board_perf_main.dart) and the S1 spike.

import 'dart:math';
import 'dart:ui' show FramePhase;

import 'package:flutter/scheduler.dart';

/// Summary of one measured run.
class FrameStats {
  FrameStats({
    required this.droppedFrames,
    required this.maxGapMs,
    required this.maxWorstMs,
    required this.frames,
    required this.seconds,
    required this.p50WorstMs,
    required this.p95BuildMs,
    required this.p95RasterMs,
    required this.p95WorstMs,
    required this.shareWithin16ms,
    required this.shareWithin8ms,
  });

  /// Screen refreshes that showed no new frame while drawing (visible stutter).
  final int droppedFrames;

  /// Longest time between two frames, in ms.
  final double maxGapMs;

  /// Slowest frame: max(build, raster) of the worst frame, in ms.
  final double maxWorstMs;

  final int frames;
  final double seconds;
  final double p50WorstMs;
  final double p95BuildMs;
  final double p95RasterMs;

  /// 95th percentile of max(build, raster): the slower thread decides the frame.
  final double p95WorstMs;

  /// Share of frames whose slower thread took at most 16.7 ms (PERF-1 needs 0.95).
  final double shareWithin16ms;

  /// Same, for 8.3 ms, the budget of a 120 Hz screen. For information only.
  final double shareWithin8ms;

  bool get passesPerf1 => shareWithin16ms >= 0.95;

  Map<String, Object> toJson() => <String, Object>{
    'frames': frames,
    'seconds': _round(seconds),
    'fps': _round(frames / seconds),
    'p50WorstMs': _round(p50WorstMs),
    'p95BuildMs': _round(p95BuildMs),
    'p95RasterMs': _round(p95RasterMs),
    'p95WorstMs': _round(p95WorstMs),
    'shareWithin16ms': _round(shareWithin16ms),
    'shareWithin8ms': _round(shareWithin8ms),
    'passesPerf1': passesPerf1,
    'droppedFrames': droppedFrames,
    'maxGapMs': _round(maxGapMs),
    'maxWorstMs': _round(maxWorstMs),
  };
}

/// Collects engine frame timings between start() and stop().
class FrameRecorder {
  FrameRecorder({required this.refreshRate});

  /// Screen refresh rate in Hz, used to count refreshes that got no frame.
  final double refreshRate;

  final List<FrameTiming> _timings = <FrameTiming>[];
  final Stopwatch _clock = Stopwatch();

  /// Starts collecting.
  void start() {
    _timings.clear();
    _clock
      ..reset()
      ..start();
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  void _onTimings(List<FrameTiming> timings) => _timings.addAll(timings);

  /// Stops collecting and returns the summary.
  /// Waits a moment first, because the engine reports timings in batches.
  Future<FrameStats> stop() async {
    _clock.stop();
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    return _summarize();
  }

  FrameStats _summarize() {
    double ms(Duration d) => d.inMicroseconds / 1000;
    final build = _timings.map((t) => ms(t.buildDuration)).toList()..sort();
    final raster = _timings.map((t) => ms(t.rasterDuration)).toList()..sort();
    final worst =
        _timings
            .map((t) => max(ms(t.buildDuration), ms(t.rasterDuration)))
            .toList()
          ..sort();
    double share(double limit) => worst.isEmpty
        ? 0
        : worst.where((v) => v <= limit).length / worst.length;
    final gaps = _vsyncGapsMs();
    final period = 1000 / refreshRate;
    // A gap of about 2 periods means 1 screen refresh had no new frame.
    final dropped = gaps
        .where((g) => g > period * 1.5)
        .fold<int>(0, (sum, g) => sum + (g / period).round() - 1);
    return FrameStats(
      droppedFrames: dropped,
      maxGapMs: gaps.isEmpty ? 0 : gaps.reduce(max),
      maxWorstMs: worst.isEmpty ? 0 : worst.last,
      frames: _timings.length,
      seconds: _clock.elapsedMicroseconds / 1e6,
      p50WorstMs: _percentile(worst, 0.50),
      p95BuildMs: _percentile(build, 0.95),
      p95RasterMs: _percentile(raster, 0.95),
      p95WorstMs: _percentile(worst, 0.95),
      shareWithin16ms: share(16.7),
      shareWithin8ms: share(8.3),
    );
  }

  /// Screen refreshes with no new frame in the gaps that start between [fromMicros] and
  /// [toMicros] (the engine clock, as Timeline.now gives it). Call after [stop].
  /// Used by PERF-3 to count the stutter right after one undo or erase.
  int droppedBetween(int fromMicros, int toMicros) {
    final starts =
        _timings
            .map((t) => t.timestampInMicroseconds(FramePhase.vsyncStart))
            .toList()
          ..sort();
    final period = 1000 / refreshRate;
    var dropped = 0;
    for (var i = 1; i < starts.length; i++) {
      if (starts[i - 1] < fromMicros || starts[i - 1] > toMicros) continue;
      final gap = (starts[i] - starts[i - 1]) / 1000;
      if (gap > period * 1.5) dropped += (gap / period).round() - 1;
    }
    return dropped;
  }

  /// How many frames started between [fromMicros] and [toMicros]. PERF-3 needs this above 0 for
  /// every window, or droppedBetween would read 0 for a clock mismatch (review m5).
  int framesBetween(int fromMicros, int toMicros) => _timings
      .map((t) => t.timestampInMicroseconds(FramePhase.vsyncStart))
      .where((s) => s >= fromMicros && s <= toMicros)
      .length;

  /// Time between the starts of consecutive frames. Build and raster times
  /// miss work done outside a frame (for example in a touch handler), but
  /// such work still delays the next frame, so it shows up here as a gap.
  List<double> _vsyncGapsMs() {
    final starts =
        _timings
            .map((t) => t.timestampInMicroseconds(FramePhase.vsyncStart))
            .toList()
          ..sort();
    return <double>[
      for (var i = 1; i < starts.length; i++)
        (starts[i] - starts[i - 1]) / 1000,
    ];
  }
}

/// Returns the value at fraction [p] of a sorted list (nearest rank).
double _percentile(List<double> sorted, double p) {
  if (sorted.isEmpty) return 0;
  final index = (p * sorted.length).ceil() - 1;
  return sorted[index.clamp(0, sorted.length - 1)];
}

double _round(double v) => (v * 100).roundToDouble() / 100;
