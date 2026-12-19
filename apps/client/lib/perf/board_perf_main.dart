// Board benchmark for PERF-1 and PERF-3: the real BoardView on a 2,000-line page, drawn by a fake
// finger, with undo and a friend's erase while drawing. Prints one PERFRESULT line with the numbers.
// Owns only the benchmark run. Built by evals/perf_board_android.ps1; not part of the app.

import 'dart:convert';
import 'dart:developer' show Timeline;
import 'dart:io';
import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../board/board_model.dart';
import '../board/board_view.dart';
import '../board/tile_layer.dart';
import '../line/ink_stroke.dart';
import '../line/line_style.dart';
import 'auto_drawer.dart';
import 'frame_recorder.dart';

/// How many lines the page starts with (PERF-1 and PERF-3 ask for 2,000).
const int seedCount = int.fromEnvironment('PERF_STROKES', defaultValue: 2000);

/// Undo or erase steps in each PERF-3 run, half a second apart.
const int actions = 10;

/// Lines added one by one for the memory check, and the most the app may grow meanwhile, in MB.
const int memoryLines = 400;
const double memoryLimitMb = 20;

/// How long after an undo or erase its stutter is counted, in microseconds.
const int actionWindowMicros = 400000;

/// Runs the benchmark app.
void main() {
  final model = BoardModel(withFakeFriend: false);
  for (final line in seedLines(seedCount)) {
    model.addFinished(line);
  }
  runApp(PerfApp(model: model));
}

/// [count] random scribbles in board widths, the same every run.
List<InkStroke> seedLines(int count) {
  final random = Random(1);
  const colors = <Color>[
    Color(0xFFE63B2E),
    Color(0xFF1F4FD8),
    Color(0xFF111111),
    Color(0xFFF2B705),
  ];
  return <InkStroke>[
    for (var i = 0; i < count; i++)
      () {
        final style = LineStyles.all[i % LineStyles.all.length];
        final line = InkStroke(
          style: style.withColor(colors[i % colors.length]),
          author: 'seed',
        );
        var x = random.nextDouble();
        var y = random.nextDouble() * boardHeight;
        for (var p = 0; p < 40; p++) {
          x = (x + random.nextDouble() * 0.06 - 0.03).clamp(0.0, 1.0);
          y = (y + random.nextDouble() * 0.06 - 0.03).clamp(0.0, boardHeight);
          line.add(InkPoint(x, y, p * 16));
        }
        return line;
      }(),
  ];
}

/// The benchmark app: only the board, full screen.
class PerfApp extends StatelessWidget {
  const PerfApp({super.key, required this.model});

  final BoardModel model;

  @override
  Widget build(BuildContext context) => WidgetsApp(
    color: const Color(0xFFFFFFFF),
    debugShowCheckedModeBanner: false,
    pageRouteBuilder: <T>(RouteSettings settings, WidgetBuilder builder) =>
        PageRouteBuilder<T>(
          settings: settings,
          pageBuilder: (context, _, _) => builder(context),
        ),
    home: PerfScreen(model: model),
  );
}

/// Shows the board and runs the benchmark after the first frame.
class PerfScreen extends StatefulWidget {
  const PerfScreen({super.key, required this.model});

  final BoardModel model;

  @override
  State<PerfScreen> createState() => _PerfScreenState();
}

/// Runs PERF-1, then PERF-3 with undo, then PERF-3 with a friend's erase.
class _PerfScreenState extends State<PerfScreen> with TickerProviderStateMixin {
  final GlobalKey _boardKey = GlobalKey();

  /// Starts the run once the board is on screen.
  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addPostFrameCallback((_) => _run());
  }

  /// The whole run; prints PERFRESULT or PERFFAIL.
  Future<void> _run() async {
    final view = View.of(context);
    final refresh = view.display.refreshRate;
    final area = await _boardArea();
    if (area == null) return _emit('PERFFAIL the board never got a size');
    // Let the first tile images finish before measuring.
    await Future<void>.delayed(const Duration(seconds: 3));
    final model = widget.model;

    final drawStats = await _draw(area, refresh, const Duration(seconds: 10));
    final drawn = model.finished.length - seedCount;
    if (drawStats.$2 == 0 || drawn != drawStats.$2) {
      return _emit('PERFFAIL sent ${drawStats.$2} lines, $drawn drawn');
    }

    final undo = await _withActions(area, refresh, model.undo);
    final random = Random(3);
    final erase = await _withActions(area, refresh, () {
      final seeded = model.finished.where((l) => l.author == 'seed').toList();
      model.removeLines(<InkStroke>[seeded[random.nextInt(seeded.length)]]);
    });

    final memory = await _memoryAfterManyLines(model);
    final perf1 = drawStats.$1.toJson();
    final worst = max(
      undo['maxDroppedPerAction'] as int,
      erase['maxDroppedPerAction'] as int,
    );
    _emit(
      'PERFRESULT ${jsonEncode(<String, Object>{'platform': Platform.operatingSystem, 'strokes': seedCount, 'logicalSize': '${area.width.round()}x${area.height.round()}', 'pixelRatio': view.devicePixelRatio, 'refreshRate': refresh, 'perf1': perf1, 'perf3Undo': undo, 'perf3Erase': erase, 'memory': memory, 'passesPerf1': perf1['passesPerf1']!, 'passesPerf3': worst <= 2 && undo['windowsHaveFrames'] == true && erase['windowsHaveFrames'] == true && undo['everyActionReachedTiles'] == true && erase['everyActionReachedTiles'] == true})}',
    );
  }

  /// Draws with the fake finger for [time] and returns the frame summary and lines sent.
  Future<(FrameStats, int)> _draw(
    Rect area,
    double refresh,
    Duration time,
  ) async {
    final recorder = FrameRecorder(refreshRate: refresh)..start();
    final sent = await AutoDrawer(vsync: this, area: area).run(time);
    return (await recorder.stop(), sent);
  }

  /// Draws for 6 s and runs [action] every half second; counts the stutter after each one.
  Future<Map<String, Object>> _withActions(
    Rect area,
    double refresh,
    void Function() action,
  ) async {
    final recorder = FrameRecorder(refreshRate: refresh)..start();
    final drawing = AutoDrawer(
      vsync: this,
      area: area,
    ).run(Duration(milliseconds: 500 * (actions + 2)));
    final times = <int>[];
    final uiMs = <double>[];
    final tilesPerAction = <int>[];
    for (var i = 0; i < actions; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      times.add(Timeline.now);
      final watch = Stopwatch()..start();
      final queuedBefore = TileLayer.queuedEver;
      action(); // the board model notifies at once, and BoardView queues the touched tiles
      uiMs.add(watch.elapsedMicroseconds / 1000);
      tilesPerAction.add(TileLayer.queuedEver - queuedBefore);
    }
    await drawing;
    final stats = await recorder.stop();
    final perAction = <int>[
      for (final t in times) recorder.droppedBetween(t, t + actionWindowMicros),
    ];
    final framesPerAction = <int>[
      for (final t in times) recorder.framesBetween(t, t + actionWindowMicros),
    ];
    return <String, Object>{
      'actions': times.length,
      'framesPerAction': framesPerAction,
      'windowsHaveFrames': framesPerAction.every((n) => n > 0),
      'tilesPerAction': tilesPerAction,
      'everyActionReachedTiles': tilesPerAction.every((n) => n > 0),
      'droppedPerAction': perAction,
      'maxDroppedPerAction': perAction.reduce(max),
      'maxActionUiMs': (uiMs.reduce(max) * 100).roundToDouble() / 100,
      ...stats.toJson(),
    };
  }

  /// Adds [memoryLines] lines one by one (one per frame) in the same small area, as a long drawing
  /// session does, and returns how much the app's process memory (RSS) grew. Note: on Ben's
  /// phone this did NOT see the tile image chain of review C1 (with the chain cut removed it
  /// grew -0.5 MB), probably because tile images live in GPU memory, which RSS does not count.
  /// The chain is bounded and tested in test/tile_layer_test.dart instead.
  Future<Map<String, Object>> _memoryAfterManyLines(BoardModel model) async {
    await Future<void>.delayed(const Duration(seconds: 2));
    final before = ProcessInfo.currentRss;
    final random = Random(4);
    for (var i = 0; i < memoryLines; i++) {
      final line = InkStroke(style: model.myStyle, author: 'memory');
      final x = 0.4 + random.nextDouble() * 0.2;
      final y = 0.7 + random.nextDouble() * 0.2;
      for (var p = 0; p < 10; p++) {
        line.add(InkPoint(x + p * 0.004, y + p * 0.002, p * 16));
      }
      model.addFinished(line);
      await Future<void>.delayed(const Duration(milliseconds: 16));
    }
    await Future<void>.delayed(const Duration(seconds: 3));
    final grownMb = (ProcessInfo.currentRss - before) / (1024 * 1024);
    return <String, Object>{
      'lines': memoryLines,
      'rssGrowthMb': (grownMb * 10).roundToDouble() / 10,
      'passes': grownMb < memoryLimitMb,
    };
  }

  /// The board's rectangle on screen, once it has a size.
  Future<Rect?> _boardArea() async {
    for (var i = 0; i < 50; i++) {
      final box = _boardKey.currentContext?.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize && !box.size.isEmpty) {
        final frame = BoardFrame.fit(box.size);
        return frame.rect.shift(box.localToGlobal(Offset.zero));
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    return null;
  }

  /// Prints the result for the eval script. Android cuts a log line at about 1000 characters,
  /// so a long result goes out as numbered PERFPART lines first, then the PERFRESULT line.
  void _emit(String line) {
    const partSize = 700;
    final parts = (line.length / partSize).ceil();
    for (var i = 0; i < parts; i++) {
      final end = min(line.length, (i + 1) * partSize);
      // The eval script reads these lines from the device log.
      // ignore: avoid_print
      print('PERFPART $i/$parts ${line.substring(i * partSize, end)}');
    }
    // ignore: avoid_print
    print(line.startsWith('PERFRESULT') ? 'PERFRESULT parts=$parts' : line);
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFFFFFFFF),
    child: SafeArea(
      child: BoardView(key: _boardKey, model: widget.model),
    ),
  );
}
