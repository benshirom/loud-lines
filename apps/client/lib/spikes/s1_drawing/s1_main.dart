// Spike S1 entry point: a bare drawing board with a busy page and a frame-time benchmark.
// Owns the spike screen: buttons, touch input, and the benchmark run that prints S1RESULT.
// Run: flutter run --profile -t lib/spikes/s1_drawing/s1_main.dart [--dart-define=S1_AUTORUN=true]

import 'dart:convert';
import 'dart:io';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../../perf/auto_drawer.dart';
import '../../perf/frame_recorder.dart';
import 'spike_board.dart';
import 'spike_painters.dart';

/// Runs the benchmark by itself after start when true.
const bool autoRun = bool.fromEnvironment('S1_AUTORUN');

/// How many random strokes the busy page has (PERF-1 uses 2,000).
const int seedCount = int.fromEnvironment('S1_STROKES', defaultValue: 2000);

/// When set, the result line is also written to this file and the app exits.
/// Needed on Windows, where a desktop app has no console to print to.
const String outFile = String.fromEnvironment('S1_OUT');

/// Starts the spike app.
void main() => runApp(const S1App());

/// Minimal app shell without Material.
class S1App extends StatelessWidget {
  const S1App({super.key});

  @override
  Widget build(BuildContext context) {
    return WidgetsApp(
      color: const Color(0xFFFFFFFF),
      debugShowCheckedModeBanner: false,
      pageRouteBuilder: <T>(RouteSettings settings, WidgetBuilder builder) =>
          PageRouteBuilder<T>(
            settings: settings,
            pageBuilder: (context, _, _) => builder(context),
          ),
      home: const S1Screen(),
    );
  }
}

/// The board with a small control bar on top.
class S1Screen extends StatefulWidget {
  const S1Screen({super.key});

  @override
  State<S1Screen> createState() => _S1ScreenState();
}

class _S1ScreenState extends State<S1Screen> with TickerProviderStateMixin {
  final SpikeBoard _board = SpikeBoard();
  final GlobalKey _canvasKey = GlobalKey();
  String _status = 'Draw, or press Benchmark.';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (autoRun) {
      // Wait until the board has a size before seeding it.
      SchedulerBinding.instance.addPostFrameCallback((_) => _runBenchmark());
    }
  }

  /// Seeds the page, then draws by itself for 10 s in each render mode,
  /// and prints one S1RESULT line with the numbers.
  Future<void> _runBenchmark() async {
    if (_busy) return;
    setState(() => _busy = true);
    final view = View.of(context);
    // On Android the first frames can come before the window has its size.
    final area = await _waitForCanvasArea();
    if (area == null) {
      _fail('Canvas never got a size; no result.');
      return;
    }
    final results = <String, Object>{};
    for (final mode in RenderMode.values) {
      setState(() => _status = 'Running ${mode.name}...');
      _board.setMode(mode);
      _board.clear();
      _board.seed(seedCount);
      await Future<void>.delayed(const Duration(seconds: 2));
      final recorder = FrameRecorder(refreshRate: view.display.refreshRate)
        ..start();
      final sent = await AutoDrawer(
        vsync: this,
        area: area,
      ).run(const Duration(seconds: 10));
      final stats = await recorder.stop();
      // Sanity check: every stroke the fake finger started must be on the board.
      // A slow device starts fewer strokes; that is a result, not a failure.
      final drawn = _board.finished.length - seedCount;
      results[mode.name] = <String, Object>{
        ...stats.toJson(),
        'strokesSent': sent,
        'strokesDrawn': drawn,
        'maxStrokeEndMs': _maxRounded(_board.strokeEndMs),
      };
      if (sent == 0 || drawn != sent) {
        _fail('Sent $sent strokes, $drawn drawn in ${mode.name}; no result.');
        return;
      }
    }
    // The loop ends in bakedImage mode with the busy page still on the board.
    results['rebuild'] = await _measureRebuild(view.display.refreshRate, area);
    final report = <String, Object>{
      'platform': Platform.operatingSystem,
      'strokes': seedCount,
      'logicalSize': '${area.width.round()}x${area.height.round()}',
      'pixelRatio': view.devicePixelRatio,
      'refreshRate': view.display.refreshRate,
      'results': results,
    };
    final line = 'S1RESULT ${jsonEncode(report)}';
    _emit(line);
    setState(() {
      _status = const JsonEncoder.withIndent(' ').convert(results);
      _busy = false;
    });
  }

  /// Prints [line], and when [outFile] is set, also writes it there and exits.
  void _emit(String line) {
    // print, not debugPrint: it must appear in profile builds (logcat / console).
    // ignore: avoid_print
    print(line);
    if (outFile.isNotEmpty) {
      File(outFile).writeAsStringSync(line);
      exit(0);
    }
  }

  /// Returns the canvas rectangle in global logical pixels once it is not empty,
  /// or null after 10 s.
  Future<Rect?> _waitForCanvasArea() async {
    for (var i = 0; i < 50; i++) {
      final box = _canvasKey.currentContext?.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize && !box.size.isEmpty) {
        // Let one more frame pass so the board's own size is set too.
        await Future<void>.delayed(const Duration(milliseconds: 500));
        return box.localToGlobal(Offset.zero) & box.size;
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    return null;
  }

  /// Rebuilds the baked image 5 times, half a second apart, while the fake
  /// finger keeps drawing. Part of the work runs on the raster thread outside
  /// frame timings, so the honest number is the dropped refreshes around it.
  Future<Map<String, Object>> _measureRebuild(
    double refreshRate,
    Rect area,
  ) async {
    setState(() => _status = 'Measuring rebuild...');
    final uiMs = <double>[];
    final recorder = FrameRecorder(refreshRate: refreshRate)..start();
    final drawing = AutoDrawer(
      vsync: this,
      area: area,
    ).run(const Duration(seconds: 3));
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      uiMs.add(_board.rebuildBaked());
    }
    await drawing;
    final stats = (await recorder.stop()).toJson();
    return <String, Object>{
      'rebuilds': uiMs.length,
      'strokesOnPage': _board.finished.length,
      'maxUiMs': _maxRounded(uiMs),
      'maxFrameMs': stats['maxWorstMs']!,
      'droppedFrames': stats['droppedFrames']!,
      'maxGapMs': stats['maxGapMs']!,
    };
  }

  /// Largest value of [values], rounded to 0.01, or 0 when empty.
  double _maxRounded(List<double> values) => values.isEmpty
      ? 0
      : (values.reduce((a, b) => a > b ? a : b) * 100).roundToDouble() / 100;

  /// Prints a failure line instead of a result, so a broken run is never counted.
  void _fail(String reason) {
    _emit('S1FAIL $reason');
    setState(() {
      _status = reason;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    return ColoredBox(
      color: const Color(0xFFFFFFFF),
      child: SafeArea(
        child: Column(
          children: <Widget>[
            _controls(),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  _board
                    ..size = constraints.biggest
                    ..pixelRatio = pixelRatio;
                  return _canvas();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The drawing surface: two layers, each in its own RepaintBoundary.
  Widget _canvas() {
    return Listener(
      key: _canvasKey,
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) => _board.begin(e.localPosition),
      onPointerMove: (e) => _board.extend(e.localPosition),
      onPointerUp: (_) => _board.end(),
      onPointerCancel: (_) => _board.end(),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          RepaintBoundary(child: CustomPaint(painter: FinishedPainter(_board))),
          RepaintBoundary(child: CustomPaint(painter: LivePainter(_board))),
        ],
      ),
    );
  }

  /// Buttons and the last result.
  Widget _controls() {
    return Container(
      color: const Color(0xFF111111),
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              _button('Mode: ${_board.mode.name}', () {
                final next = _board.mode == RenderMode.vectorPaths
                    ? RenderMode.bakedImage
                    : RenderMode.vectorPaths;
                setState(() => _board.setMode(next));
              }),
              _button('Seed $seedCount', () => _board.seed(seedCount)),
              _button('Clear', _board.clear),
              _button('Benchmark', _runBenchmark),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _status,
            maxLines: 12,
            style: const TextStyle(color: Color(0xFFFFFFFF), fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _button(String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: _busy ? null : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        color: _busy ? const Color(0xFF555555) : const Color(0xFFE63B2E),
        child: Text(label, style: const TextStyle(color: Color(0xFFFFFFFF))),
      ),
    );
  }
}
