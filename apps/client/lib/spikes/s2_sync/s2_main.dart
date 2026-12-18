// Spike S2 entry point: two devices draw on one live board through Supabase Realtime.
// Owns the spike screen and the automatic runs: "drawer" measures cost and round trips, "watcher" answers.
// Run: flutter run --profile -t lib/spikes/s2_sync/s2_main.dart --dart-define-from-file=<client keys> --dart-define=S2_ROLE=drawer|watcher

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../s1_drawing/auto_drawer.dart';
import '../s1_drawing/spike_board.dart';
import '../s1_drawing/spike_painters.dart';
import 'live_session.dart';
import 'supabase_live_transport.dart';

const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const String supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

/// Empty for manual use; "drawer" or "watcher" for an automatic run.
const String role = String.fromEnvironment('S2_ROLE');

/// Both devices must use the same channel; the eval script picks a fresh one per run.
const String channelName = String.fromEnvironment(
  'S2_CHANNEL',
  defaultValue: 's2-spike',
);

/// How long the drawer draws while the other device watches.
const int drawSeconds = int.fromEnvironment(
  'S2_DRAW_SECONDS',
  defaultValue: 60,
);

/// How long the watcher stays before it reports and leaves.
const int watchSeconds = int.fromEnvironment(
  'S2_WATCH_SECONDS',
  defaultValue: 150,
);

/// When set, the result line is also written to this file and the app exits.
const String outFile = String.fromEnvironment('S2_OUT');

/// Starts the spike app.
void main() => runApp(const S2App());

/// Minimal app shell without Material.
class S2App extends StatelessWidget {
  const S2App({super.key});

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
      home: const S2Screen(),
    );
  }
}

/// The shared board with a status line on top.
class S2Screen extends StatefulWidget {
  const S2Screen({super.key});

  @override
  State<S2Screen> createState() => _S2ScreenState();
}

class _S2ScreenState extends State<S2Screen> with TickerProviderStateMixin {
  final SpikeBoard _local = SpikeBoard();
  final SpikeBoard _remote = SpikeBoard();
  final GlobalKey _canvasKey = GlobalKey();
  final String _deviceId = _randomId();
  late final SupabaseLiveTransport _transport = SupabaseLiveTransport(
    url: supabaseUrl,
    publishableKey: supabaseKey,
    channelName: channelName,
    deviceId: _deviceId,
  );
  late final LiveSession _session = LiveSession(
    transport: _transport,
    deviceId: _deviceId,
  )..onRemoteBatch = _drawRemote;
  int? _remoteStrokeId;
  String _status = 'Connecting...';

  @override
  void initState() {
    super.initState();
    _transport.peers.addListener(() => setState(() {}));
    SchedulerBinding.instance.addPostFrameCallback((_) => _start());
  }

  /// Connects, then runs the automatic role if one was given.
  Future<void> _start() async {
    if (supabaseUrl.isEmpty || supabaseKey.isEmpty) {
      _emit('S2FAIL Missing SUPABASE_URL or SUPABASE_PUBLISHABLE_KEY.');
      return;
    }
    try {
      await _transport.connect();
    } catch (error) {
      _emit('S2FAIL Could not join channel: $error');
      return;
    }
    _session.start();
    setState(() => _status = 'Connected as $_deviceId ($role)');
    if (role == 'drawer') await _runDrawer();
    if (role == 'watcher') await _runWatcher();
  }

  /// Draws alone first (COST-1: must send nothing), then waits for the other
  /// device and draws for [drawSeconds] while timing round trips.
  Future<void> _runDrawer() async {
    final area = await _waitForCanvasArea();
    if (area == null) return _emit('S2FAIL Canvas never got a size.');

    // Phase A: alone.
    Map<String, Object>? alone;
    if (_transport.peers.value == 0) {
      setState(() => _status = 'Drawing alone (COST-1)...');
      _session.resetCounters();
      final strokes = await AutoDrawer(
        vsync: this,
        area: area,
      ).run(const Duration(seconds: 10));
      alone = <String, Object>{
        'strokes': strokes,
        'batchesSent': _session.batchesSent,
        'batchesSuppressed': _session.batchesSuppressed,
        'passesCost1':
            _session.batchesSent == 0 && _session.batchesSuppressed > 0,
      };
    }

    // Phase B: together.
    setState(() => _status = 'Waiting for the other device...');
    for (var i = 0; i < 360 && _transport.peers.value == 0; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    if (_transport.peers.value == 0) {
      return _emit('S2FAIL No other device joined within 180 s.');
    }
    await Future<void>.delayed(const Duration(seconds: 2));
    setState(() => _status = 'Drawing together for $drawSeconds s...');
    _session.resetCounters();
    final presenceBefore = _transport.presenceEventsReceived;
    final strokes = await AutoDrawer(
      vsync: this,
      area: area,
    ).run(Duration(seconds: drawSeconds));
    // Give the last acks time to come back.
    await Future<void>.delayed(const Duration(seconds: 3));

    final rtts = List<double>.of(_session.roundTripsMs)..sort();
    final minutes = drawSeconds / 60;
    final report = <String, Object>{
      'platform': Platform.operatingSystem,
      'channel': channelName,
      'alone': alone ?? 'skipped: other device was already there',
      'together': <String, Object>{
        'seconds': drawSeconds,
        'strokes': strokes,
        'batchesSent': _session.batchesSent,
        'acksReceived': rtts.length,
        'lostOrLate': _session.batchesSent - rtts.length,
        'rttP50Ms': _round(_percentile(rtts, 0.50)),
        'rttP95Ms': _round(_percentile(rtts, 0.95)),
        'rttMaxMs': _round(rtts.isEmpty ? 0 : rtts.last),
        'passesSync1': rtts.isNotEmpty && _percentile(rtts, 0.95) < 1000,
        'pointsPerBatch': _round(
          _session.batchesSent == 0
              ? 0
              : _session.pointsSent / _session.batchesSent,
        ),
        'bytesPerBatch': _round(
          _session.batchesSent == 0
              ? 0
              : _session.bytesSent / _session.batchesSent,
        ),
        'batchesPerMinute': _round(_session.batchesSent / minutes),
        'presenceEventsReceived':
            _transport.presenceEventsReceived - presenceBefore,
      },
    };
    _emit('S2RESULT ${jsonEncode(report)}');
  }

  /// Stays on the board, answering every batch, then reports what it saw.
  Future<void> _runWatcher() async {
    setState(() => _status = 'Watching for $watchSeconds s...');
    await Future<void>.delayed(Duration(seconds: watchSeconds));
    final report = <String, Object>{
      'platform': Platform.operatingSystem,
      'channel': channelName,
      'batchesReceived': _session.batchesReceived,
      'acksSent': _session.acksSent,
      'remoteStrokesShown': _remote.finished.length,
      'presenceEventsReceived': _transport.presenceEventsReceived,
    };
    _emit('S2WATCH ${jsonEncode(report)}');
  }

  /// Draws a batch from the other device on the remote layer.
  void _drawRemote(RemoteBatch batch) {
    final size = _remote.size;
    final points = batch.points
        .map((p) => Offset(p.dx * size.width, p.dy * size.height))
        .toList();
    if (batch.strokeId != _remoteStrokeId) {
      _remote.end();
      _remoteStrokeId = batch.strokeId;
      if (points.isNotEmpty) _remote.begin(points.first);
      points.skip(1).forEach(_remote.extend);
    } else {
      points.forEach(_remote.extend);
    }
    if (batch.ended) {
      _remote.end();
      _remoteStrokeId = null;
    }
  }

  /// Returns the canvas rectangle in global logical pixels once it is not empty.
  Future<Rect?> _waitForCanvasArea() async {
    for (var i = 0; i < 50; i++) {
      final box = _canvasKey.currentContext?.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize && !box.size.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        return box.localToGlobal(Offset.zero) & box.size;
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    return null;
  }

  /// Prints [line], and when [outFile] is set, also writes it there and exits.
  void _emit(String line) {
    // ignore: avoid_print
    print(line);
    if (outFile.isNotEmpty) {
      File(outFile).writeAsStringSync(line);
      exit(0);
    }
    if (mounted) setState(() => _status = line.split(' ').first);
  }

  @override
  Widget build(BuildContext context) {
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    return ColoredBox(
      color: const Color(0xFFFFFFFF),
      child: SafeArea(
        child: Column(
          children: <Widget>[
            Container(
              color: const Color(0xFF111111),
              padding: const EdgeInsets.all(10),
              width: double.infinity,
              child: Text(
                '$_status | others here: ${_transport.peers.value}',
                style: const TextStyle(color: Color(0xFFFFFFFF), fontSize: 13),
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  for (final board in <SpikeBoard>[_local, _remote]) {
                    board
                      ..size = constraints.biggest
                      ..pixelRatio = pixelRatio;
                  }
                  return _canvas(constraints.biggest);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The board: the other device's lines under ours, each in its own layer.
  Widget _canvas(Size size) {
    Offset unit(Offset p) => Offset(p.dx / size.width, p.dy / size.height);
    return Listener(
      key: _canvasKey,
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        _local.begin(e.localPosition);
        _session.localDown(unit(e.localPosition));
      },
      onPointerMove: (e) {
        _local.extend(e.localPosition);
        _session.localMove(unit(e.localPosition));
      },
      onPointerUp: (_) {
        _local.end();
        _session.localUp();
      },
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          RepaintBoundary(
            child: CustomPaint(painter: FinishedPainter(_remote)),
          ),
          RepaintBoundary(child: CustomPaint(painter: LivePainter(_remote))),
          RepaintBoundary(child: CustomPaint(painter: FinishedPainter(_local))),
          RepaintBoundary(child: CustomPaint(painter: LivePainter(_local))),
        ],
      ),
    );
  }
}

/// A short random id for this device, new on every start.
String _randomId() {
  final random = Random();
  return List<String>.generate(
    8,
    (_) => random.nextInt(16).toRadixString(16),
  ).join();
}

/// Value at fraction [p] of a sorted list (nearest rank).
double _percentile(List<double> sorted, double p) {
  if (sorted.isEmpty) return 0;
  final index = (p * sorted.length).ceil() - 1;
  return sorted[index.clamp(0, sorted.length - 1)];
}

double _round(double v) => (v * 100).roundToDouble() / 100;
