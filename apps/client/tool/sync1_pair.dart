// Two devices on one board for evals SYNC-1, COST-1 and COST-2 against the local stack: device A draws
// with a fake finger; device B measures how long each point takes to appear, and how long a finished
// line takes to arrive through sync after the hint. Runs the app's own LiveSession, engine and channel.
// Usage: dart tool/sync1_pair.dart [--seconds 60]   Env: LL_SUPABASE_URL, LL_SUPABASE_KEY (local stack).
// Prints one JSON line with the measurements; evals/sync1.mjs checks the thresholds.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:loudlines/sync/board_op.dart';
import 'package:loudlines/sync/live_channel.dart';
import 'package:loudlines/sync/live_session.dart';
import 'package:loudlines/sync/page_state.dart';
import 'package:loudlines/sync/supabase_op_server.dart';
import 'package:loudlines/sync/sync_engine.dart';
import 'package:supabase/supabase.dart';

/// An outbox in memory (this eval does not kill devices).
class _MemoryOutbox implements OutboxStore {
  OutboxState _state = const OutboxState(null, <BoardOp>[]);

  @override
  Future<OutboxState> load(String boardId) async => _state;

  @override
  Future<void> save(String boardId, OutboxState state) async => _state = state;
}

/// One device: a guest session, its engine, channel and live session.
class _Device {
  _Device(this.client, this.board, String name)
    : me = client.auth.currentUser!.id {
    engine = SyncEngine(
      boardId: board,
      me: me,
      server: SupabaseOpServer(client),
      store: _MemoryOutbox(),
    );
    link = SupabaseLiveLink(
      client: client,
      boardId: board,
      userId: me,
      deviceId: '$name-${Random().nextInt(1 << 30)}',
    );
    session = LiveSession(engine: engine, link: link);
  }

  final SupabaseClient client;
  final String board;
  final String me;
  late final SyncEngine engine;
  late final SupabaseLiveLink link;
  late final LiveSession session;
}

/// A fresh guest, like a new install.
Future<SupabaseClient> _guest(String name) async {
  final client = SupabaseClient(
    Platform.environment['LL_SUPABASE_URL']!,
    Platform.environment['LL_SUPABASE_KEY']!,
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  await client.auth.signInAnonymously(data: <String, Object?>{'name': name});
  return client;
}

/// Percentile [q] (0..1) of [values], or null when empty.
double? _pct(List<double> values, double q) {
  if (values.isEmpty) return null;
  final sorted = List<double>.of(values)..sort();
  return sorted[min(sorted.length - 1, (q * sorted.length).floor())];
}

/// Draws with a fake finger for [seconds]: 120 points per second, lines of 0.3 to 1.5 s with short
/// pauses. Calls [onPoint] with each point's line id, index and time.
Future<int> _fakeFinger(
  _Device a,
  int seconds,
  Random random,
  void Function(String line, int index, int atMs)? onPoint,
  void Function(String line, int atMs)? onUp,
) async {
  final clock = Stopwatch()..start();
  var lines = 0;
  while (clock.elapsedMilliseconds < seconds * 1000) {
    final lineMs = 300 + random.nextInt(1200);
    final start = clock.elapsedMilliseconds;
    var index = 0;
    a.session.down(
      OpPoint(random.nextDouble(), random.nextDouble() * 1.6, 0),
      style: 'brush',
      color: 0xFF1F4E9C,
    );
    final id = a.session.currentLineId!;
    onPoint?.call(id, index++, DateTime.now().millisecondsSinceEpoch);
    while (clock.elapsedMilliseconds - start < lineMs) {
      await Future<void>.delayed(const Duration(milliseconds: 8));
      a.session.move(
        OpPoint(
          random.nextDouble(),
          random.nextDouble() * 1.6,
          clock.elapsedMilliseconds - start,
        ),
      );
      onPoint?.call(id, index++, DateTime.now().millisecondsSinceEpoch);
    }
    onUp?.call(id, DateTime.now().millisecondsSinceEpoch);
    await a.session.up();
    lines++;
    await Future<void>.delayed(
      Duration(milliseconds: 100 + random.nextInt(300)),
    );
  }
  return lines;
}

Future<void> main(List<String> args) async {
  final i = args.indexOf('--seconds');
  final seconds = i >= 0 ? int.parse(args[i + 1]) : 60;
  final random = Random(7);

  // A makes a board and invites B.
  final clientA = await _guest('Ada');
  final clientB = await _guest('Bo');
  final board = await clientA.rpc<String>(
    'create_board',
    params: <String, Object?>{'p_name': 'SYNC-1', 'p_kind': 'couple'},
  );
  final invite = await clientA.rpc<List<dynamic>>(
    'create_invite',
    params: <String, Object?>{'p_board_id': board},
  );
  final code = (invite.first as Map)['code'] as String;
  final joined = await clientB.rpc<Map<String, dynamic>>(
    'join_board',
    params: <String, Object?>{'p_code': code},
  );
  if (joined['status'] != 'joined') throw StateError('join: $joined');

  final a = _Device(clientA, board, 'A');
  final b = _Device(clientB, board, 'B');

  // COST-1 on the real channel: A alone on the board draws for 5 s.
  await a.session.start();
  await _fakeFinger(a, 5, random, null, null);
  final aloneSent = a.session.batcher.sent;
  final aloneHints = a.session.hintsSent;

  // B arrives; wait until A sees B.
  await b.session.start();
  final waitStart = DateTime.now();
  while (!a.link.othersHere) {
    if (DateTime.now().difference(waitStart).inSeconds > 20) {
      throw StateError('A never saw B on the board');
    }
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }

  // SYNC-1: time from the finger to B's live ink; and from A's finger up to the line in B's engine.
  final drawnAt = <String, int>{};
  final upAt = <String, int>{};
  final seenPoints = <String, int>{};
  final pointLatency = <double>[];
  final lineLatency = <double>[];
  final arrived = <String>{};
  var measuring = true; // lines that arrive only through the final sync do not count as hint arrivals
  b.session.onChange = () {
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final line in b.session.ink.lines) {
      final seen = seenPoints[line.id] ?? 0;
      for (var k = seen; k < line.points.length; k++) {
        final at = drawnAt['${line.id}#$k'];
        if (at != null) pointLatency.add((now - at).toDouble());
      }
      seenPoints[line.id] = line.points.length;
    }
  };
  // Wrap the session's own callback (it removes landed live lines); never replace it.
  final sessionOnChange = b.engine.onChange;
  b.engine.onChange = () {
    sessionOnChange?.call();
    if (!measuring) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final op in b.engine.confirmed) {
      final up = upAt[op.id];
      if (up != null && arrived.add(op.id)) {
        lineLatency.add((now - up).toDouble());
      }
    }
  };

  final sentBefore = a.session.batcher.sent;
  final presenceBefore = a.link.presenceEvents;
  final clock = Stopwatch()..start();
  final lines = await _fakeFinger(
    a,
    seconds,
    random,
    (line, index, at) => drawnAt['$line#$index'] = at,
    (line, at) => upAt[line] = at,
  );
  final drawingMs = clock.elapsedMilliseconds;
  final batches = a.session.batcher.sent - sentBefore;

  final presence = a.link.presenceEvents - presenceBefore;

  // Give the last batch and hint time to arrive, then stop counting hint arrivals.
  await Future<void>.delayed(const Duration(seconds: 2));
  measuring = false;
  final ghosts =
      b.session.ink.lines.length; // live copies left after their lines landed
  await a.engine.resume();
  await b.engine.resume();
  final same =
      jsonEncode(PageState.visible(a.engine.all).map((x) => x.id).toList()) ==
      jsonEncode(PageState.visible(b.engine.all).map((x) => x.id).toList());

  stdout.writeln(
    jsonEncode(<String, Object?>{
      'alone_batches_sent': aloneSent,
      'alone_hints_sent': aloneHints,
      'drawing_seconds': drawingMs / 1000,
      'lines': lines,
      'batches_sent': batches,
      'batches_per_minute': batches * 60000 / drawingMs,
      'points_measured': pointLatency.length,
      'points_drawn': drawnAt.length,
      'point_latency_ms': <String, Object?>{
        'p50': _pct(pointLatency, 0.5),
        'p95': _pct(pointLatency, 0.95),
        'max': _pct(pointLatency, 1),
      },
      'lines_arrived_by_hint': lineLatency.length,
      'line_latency_ms': <String, Object?>{
        'p50': _pct(lineLatency, 0.5),
        'p95': _pct(lineLatency, 0.95),
        'max': _pct(lineLatency, 1),
      },
      'hints_sent': a.session.hintsSent,
      'presence_events_received': presence,
      'messages_per_minute': (batches + presence) * 60000 / drawingMs,
      'ghost_live_lines': ghosts,
      'boards_identical': same,
      'visible_lines': PageState.visible(b.engine.all).length,
    }),
  );
  await a.session.stop();
  await b.session.stop();
  exit(0);
}
