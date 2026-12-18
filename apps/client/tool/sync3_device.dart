// One simulated device for eval SYNC-3: the app's own sync engine, Supabase server and file outbox,
// run as its own process so the eval can kill it hard (like a killed app) and start it again.
// Owns the device modes (draw offline, draw with lost answers, start offline, reopen); evals/sync3.mjs
// drives it.
// Usage: dart run tool/sync3_device.dart --mode <draw-offline|answers-lost|start-offline|reopen> --dir <folder>
//        --board <id> [--lines N] [--erase] [--undo] [--seed N]
// Env: LL_SUPABASE_URL, LL_SUPABASE_KEY (local stack), LL_REFRESH_TOKEN for the first run.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:loudlines/sync/board_op.dart';
import 'package:loudlines/sync/file_outbox.dart';
import 'package:loudlines/sync/page_state.dart';
import 'package:loudlines/sync/supabase_op_server.dart';
import 'package:loudlines/sync/sync_engine.dart';
import 'package:supabase/supabase.dart';

/// Cuts the network on purpose: offline before the call, or the answer lost after it.
class NetworkGate implements OpServer {
  NetworkGate(this.inner);

  final OpServer inner;
  bool offline = false;
  bool loseAnswers = false;

  Future<T> _pass<T>(Future<T> Function() call) async {
    if (offline) throw const OfflineException('gate: offline');
    final result = await call();
    if (loseAnswers) throw const OfflineException('gate: answer lost');
    return result;
  }

  @override
  Future<InsertResult> insert(String boardId, BoardOp op) =>
      _pass(() => inner.insert(boardId, op));

  @override
  Future<List<BoardOp>> fetchAfter(
    String pageId,
    int afterSeq, {
    int limit = 1000,
  }) => _pass(() => inner.fetchAfter(pageId, afterSeq, limit: limit));

  @override
  Future<String> livePage(String boardId) =>
      _pass(() => inner.livePage(boardId));

  @override
  Future<String> clearPage(String boardId, String pageId) =>
      _pass(() => inner.clearPage(boardId, pageId));

  @override
  Future<Set<String>> knownIds(String pageId, List<String> ids) =>
      _pass(() => inner.knownIds(pageId, ids));

  @override
  Future<PageSnapshot?> latestSnapshot(String pageId) =>
      _pass(() => inner.latestSnapshot(pageId));

  @override
  Future<bool> saveSnapshot(String pageId, int uptoSeq, List<PageItem> items) =>
      _pass(() => inner.saveSnapshot(pageId, uptoSeq, items));
}

/// An outbox that keeps nothing, for reading the server's truth with a fresh engine.
class _NoOutbox implements OutboxStore {
  @override
  Future<OutboxState> load(String boardId) async =>
      const OutboxState(null, <BoardOp>[]);

  @override
  Future<void> save(String boardId, OutboxState state) async {}
}

/// The value after "--name", or null.
String? _arg(List<String> args, String name) {
  final i = args.indexOf('--$name');
  return i >= 0 && i + 1 < args.length ? args[i + 1] : null;
}

/// Signs in from the saved session (or the first refresh token) and saves the new one, as the app does.
Future<SupabaseClient> _signIn(Directory dir) async {
  final client = SupabaseClient(
    Platform.environment['LL_SUPABASE_URL']!,
    Platform.environment['LL_SUPABASE_KEY']!,
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  final saved = File('${dir.path}${Platform.pathSeparator}session.json');
  final token = await saved.exists()
      ? (jsonDecode(await saved.readAsString())
                as Map<String, Object?>)['refresh_token']!
            as String
      : Platform.environment['LL_REFRESH_TOKEN']!;
  final session = (await client.auth.setSession(token)).session!;
  final temporary = File('${saved.path}.tmp');
  await temporary.writeAsString(
    jsonEncode(<String, Object?>{'refresh_token': session.refreshToken}),
    flush: true,
  );
  await temporary.rename(saved.path);
  return client;
}

Future<void> main(List<String> args) async {
  final mode = _arg(args, 'mode')!;
  final dir = Directory(_arg(args, 'dir')!)..createSync(recursive: true);
  final board = _arg(args, 'board')!;
  final lines = int.parse(_arg(args, 'lines') ?? '3');
  final random = Random(int.parse(_arg(args, 'seed') ?? '1'));

  final client = await _signIn(dir);
  final me = client.auth.currentUser!.id;
  final gate = NetworkGate(SupabaseOpServer(client));
  // start-offline: the app starts with no network at all and must still let the person draw.
  gate.offline = mode == 'start-offline';
  final engine = SyncEngine(
    boardId: board,
    me: me,
    server: gate,
    store: FileOutbox(dir),
  );
  await engine.open();

  if (mode == 'reopen') {
    final fresh = SyncEngine(
      boardId: board,
      me: me,
      server: SupabaseOpServer(client),
      store: _NoOutbox(),
    );
    await fresh.open();
    stdout.writeln(
      jsonEncode(<String, Object?>{
        'pending': engine.pending.length,
        'page': engine.pageId,
        'visible': engine.visible.map((i) => i.id).toList(),
        'server_visible': PageState.visible(fresh.confirmed)
            .map((i) => i.id)
            .toList(),
      }),
    );
    exit(0);
  }

  // Draw without a working network, then wait to be killed.
  final firstOnline = engine.visible.isEmpty ? null : engine.visible.first.id;
  gate.offline = mode == 'draw-offline' || mode == 'start-offline';
  gate.loseAnswers = mode == 'answers-lost';
  final drawn = <List<List<num>>>[];
  for (var k = 0; k < lines; k++) {
    final op = engine.newStroke(
      style: 'brush',
      color: 0xFF1F4E9C,
      points: <OpPoint>[
        for (var p = 0; p < 4; p++)
          OpPoint(random.nextDouble(), random.nextDouble() * 1.6, p * 16),
      ],
    );
    drawn.add(<List<num>>[for (final p in op.points) p.toJson()]);
    await engine.add(op);
  }
  if (args.contains('--erase') && firstOnline != null) {
    await engine.add(engine.newErase(removed: <String>[firstOnline]));
  }
  if (args.contains('--undo')) await engine.undo();
  stdout.writeln(
    jsonEncode(<String, Object?>{
      'ready': true,
      'pending': engine.pending.length,
      'drawn': drawn,
    }),
  );
  await Completer<void>().future; // wait here until the eval kills this process
}
