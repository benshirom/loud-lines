// Spike S4 entry point: the Windows desktop pane, with mode buttons and an automatic Win+D test.
// Owns the spike screen and the test run that prints S4RESULT; the window work is native (desktop_pane.cpp).
// Run: flutter run -d windows --profile -t lib/spikes/s4_pane/s4_main.dart [--dart-define=S4_AUTORUN=true]

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Runs the Win+D test by itself after start when true.
const bool autoRun = bool.fromEnvironment('S4_AUTORUN');

/// When set, the result line is also written to this file and the app exits.
const String outFile = String.fromEnvironment('S4_OUT');

/// Show-desktop rounds per mode.
const int rounds = int.fromEnvironment('S4_ROUNDS', defaultValue: 5);

/// Mode to switch to at start (normal, desktop or pinned), for the WIN-1 checks.
const String startMode = String.fromEnvironment('S4_START_MODE');

/// When set, the pane state is written to this file every 2 s, so a script
/// or a person can see what happened after sleep, a scale change or an Explorer restart.
const String stateFile = String.fromEnvironment('S4_STATE_FILE');

/// The native side of the pane (windows/runner/desktop_pane.cpp).
const MethodChannel paneChannel = MethodChannel('loudlines/pane');

/// Starts the spike app.
void main() => runApp(const S4App());

/// Minimal app shell without Material.
class S4App extends StatelessWidget {
  const S4App({super.key});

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
      home: const S4Screen(),
    );
  }
}

/// Mode buttons on top, a surface that counts touches below.
class S4Screen extends StatefulWidget {
  const S4Screen({super.key});

  @override
  State<S4Screen> createState() => _S4ScreenState();
}

class _S4ScreenState extends State<S4Screen> {
  final List<Offset> _dots = <Offset>[];
  int _touches = 0;
  String _mode = 'normal';
  String _status = 'Pick a mode.';

  @override
  void initState() {
    super.initState();
    if (autoRun) {
      SchedulerBinding.instance.addPostFrameCallback((_) => _runTest());
    }
    if (startMode.isNotEmpty) {
      SchedulerBinding.instance.addPostFrameCallback(
        (_) => _setMode(startMode),
      );
    }
    if (stateFile.isNotEmpty) {
      Timer.periodic(const Duration(seconds: 2), (_) => _writeState());
    }
  }

  /// Writes the current pane state and the touch count to [stateFile].
  Future<void> _writeState() async {
    final state = await _state();
    state['touches'] = _touches;
    state['writtenAt'] = DateTime.now().toIso8601String();
    await File(stateFile).writeAsString(jsonEncode(state));
  }

  Future<void> _setMode(String mode) async {
    await paneChannel.invokeMethod<void>('setMode', mode);
    setState(() => _mode = mode);
  }

  Future<Map<String, dynamic>> _state() async {
    final json = await paneChannel.invokeMethod<String>('state');
    return jsonDecode(json!) as Map<String, dynamic>;
  }

  /// For each mode: press Win+D, check the pane is still on screen and takes
  /// a click, then press Win+D again to give the user their windows back.
  /// Normal mode is the control: it should disappear, which proves the check works.
  Future<void> _runTest() async {
    final results = <String, Object>{};
    for (final mode in <String>['normal', 'desktop', 'pinned']) {
      setState(() => _status = 'Testing $mode...');
      await _setMode(mode);
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      var visible = 0;
      var clicked = 0;
      for (var round = 0; round < rounds; round++) {
        await paneChannel.invokeMethod<void>('pressShowDesktop');
        await Future<void>.delayed(const Duration(seconds: 2));
        final state = await _state();
        if (state['visible'] == true) {
          visible++;
          // Only click when the pane is there, so we never click the user's desktop.
          final before = _touches;
          await paneChannel.invokeMethod<void>('clickCenter');
          await Future<void>.delayed(const Duration(milliseconds: 600));
          if (_touches > before) clicked++;
        }
        await paneChannel.invokeMethod<void>('pressShowDesktop');
        await Future<void>.delayed(const Duration(seconds: 2));
      }
      results[mode] = <String, Object>{
        'rounds': rounds,
        'visibleAfterShowDesktop': visible,
        'clickWorked': clicked,
      };
    }
    final state = await _state();
    await _setMode('normal');
    _emit(
      'S4RESULT ${jsonEncode(<String, Object>{'results': results, 'events': state['events'] as Object, 'dpi': state['dpi'] as Object})}',
    );
  }

  /// Prints [line], and when [outFile] is set, also writes it there and exits.
  void _emit(String line) {
    // ignore: avoid_print
    print(line);
    if (outFile.isNotEmpty) {
      File(outFile).writeAsStringSync(line);
      exit(0);
    }
    setState(() => _status = line);
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFFFFF4D6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            color: const Color(0xFF111111),
            padding: const EdgeInsets.all(8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final mode in <String>['normal', 'desktop', 'pinned'])
                  _button(mode, mode == _mode, () => _setMode(mode)),
                _button('Test Win+D', false, _runTest),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              'mode: $_mode | touches: $_touches\n$_status',
              maxLines: 6,
              style: const TextStyle(color: Color(0xFF111111), fontSize: 12),
            ),
          ),
          Expanded(
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) => setState(() {
                _touches++;
                _dots.add(e.localPosition);
              }),
              onPointerMove: (e) => setState(() => _dots.add(e.localPosition)),
              child: CustomPaint(painter: _DotsPainter(_dots)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _button(String label, bool selected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        color: selected ? const Color(0xFFE63B2E) : const Color(0xFF444444),
        child: Text(label, style: const TextStyle(color: Color(0xFFFFFFFF))),
      ),
    );
  }
}

/// Draws where the pane was touched, to show that drawing reaches it.
class _DotsPainter extends CustomPainter {
  _DotsPainter(this.dots);

  final List<Offset> dots;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xFF1F4FD8);
    for (final dot in dots) {
      canvas.drawCircle(dot, 4, paint);
    }
  }

  @override
  bool shouldRepaint(_DotsPainter oldDelegate) => true;
}
