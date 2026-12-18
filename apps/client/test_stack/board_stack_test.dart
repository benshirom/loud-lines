// End-to-end check of the synced board against the local Supabase stack (decision 0012): two guests,
// each with the app's own BoardModel opened by openMyBoard, draw and erase; the other board follows.
// Runs only when LL_SUPABASE_URL and LL_SUPABASE_KEY are set (evals/board_screen.mjs sets them).
// Usage: flutter test test_stack   (from apps/client, local stack running)

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:loudlines/board/board_model.dart';
import 'package:loudlines/sync/board_op.dart';
import 'package:loudlines/sync/board_opener.dart';
import 'package:loudlines/sync/file_outbox.dart';
import 'package:loudlines/sync/page_state.dart';
import 'package:loudlines/sync/supabase_op_server.dart';
import 'package:loudlines/sync/sync_engine.dart';
import 'package:supabase/supabase.dart';

final String? _url = Platform.environment['LL_SUPABASE_URL'];
final String? _key = Platform.environment['LL_SUPABASE_KEY'];

/// A fresh guest, like a new install.
Future<SupabaseClient> _guest(String name) async {
  final client = SupabaseClient(
    _url!,
    _key!,
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  await client.auth.signInAnonymously(data: <String, Object?>{'name': name});
  return client;
}

/// Waits up to [seconds] for [done].
Future<void> _until(bool Function() done, {int seconds = 10}) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (!done()) {
    if (DateTime.now().isAfter(end)) throw StateError('timed out');
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

/// Draws a straight line with points 8 ms apart, like a finger.
Future<void> _draw(BoardModel model, double x0, double x1, double y) async {
  model.down(x0, y);
  for (var i = 1; i <= 30; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 8));
    model.move(x0 + (x1 - x0) * i / 30, y);
  }
  model.up();
}

void main() {
  final skip = _url == null || _key == null
      ? 'set LL_SUPABASE_URL and LL_SUPABASE_KEY (local stack)'
      : null;

  test(
    'two synced boards on the local stack follow each other',
    () async {
      HttpOverrides.global =
          null; // the test binding may block real network calls
      final temp = await Directory.systemTemp.createTemp('ll-board-');
      final clientA = await _guest('Ada');
      final clientB = await _guest('Bo');

      // A has no board yet: openMyBoard makes one. Then A invites B.
      final openedA = await openMyBoard(
        clientA,
        root: Directory('${temp.path}/a'),
        newBoardName: 'Our board',
      );
      final a = BoardModel(withFakeFriend: false);
      await a.attach(openedA.session, title: openedA.name);
      final invite = await clientA.rpc<List<dynamic>>(
        'create_invite',
        params: <String, Object?>{'p_board_id': openedA.session.engine.boardId},
      );
      final joined = await clientB.rpc<Map<String, dynamic>>(
        'join_board',
        params: <String, Object?>{'p_code': (invite.first as Map)['code']},
      );
      expect(joined['status'], 'joined');

      // B opens "my board": the one it just joined.
      final openedB = await openMyBoard(
        clientB,
        root: Directory('${temp.path}/b'),
        newBoardName: 'Other',
      );
      expect(openedB.session.engine.boardId, openedA.session.engine.boardId);
      expect(openedB.name, 'Our board');
      final b = BoardModel(withFakeFriend: false);
      await b.attach(openedB.session, title: openedB.name);
      await _until(() => a.friendIsHere && b.friendIsHere);

      // A draws: B sees it live while drawn, then stored.
      var sawLive = false;
      void watch() => sawLive = sawLive || b.friendsLive.isNotEmpty;
      b.addListener(watch);
      await _draw(a, 0.1, 0.9, 0.5);
      await _until(() => b.finished.length == 1);
      b.removeListener(watch);
      expect(sawLive, isTrue, reason: 'the line showed live before it landed');
      await _until(() => b.friendsLive.isEmpty);
      expect(b.finished.single.author, openedA.session.engine.me);

      // From here B never polls: erase, undo and clear must reach it live (hints in the batches).
      // A erases the middle: B gets the two pieces.
      a
        ..pickEraser(Tool.erasePart)
        ..down(0.5, 0.4)
        ..move(0.5, 0.6)
        ..up();
      expect(a.finished, hasLength(2));
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await _until(() => b.finished.length == 2);

      // A undoes the erase: the whole line is back on both.
      a.undo();
      await _until(() => a.finished.length == 1);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await _until(() => b.finished.length == 1);

      // A clears the board: both move to the new, empty page.
      expect(await a.clearBoard(), ClearResult.done);
      await _until(() => a.finished.isEmpty);
      await _until(() => b.finished.isEmpty);

      await a.detach();
      await b.detach();
      await temp.delete(recursive: true);
    },
    skip: skip,
    timeout: const Timeout(Duration(seconds: 90)),
  );

  test(
    'a snapshot on the local stack: written, kept, and a fresh device opens from it',
    () async {
      HttpOverrides.global = null;
      final temp = await Directory.systemTemp.createTemp('ll-snap-');
      final client = await _guest('Cy');
      final board = await client.rpc<String>(
        'create_board',
        params: <String, Object?>{'p_name': 'Snapshots', 'p_kind': 'couple'},
      );
      SyncEngine engine(String folder, int every) => SyncEngine(
        boardId: board,
        me: client.auth.currentUser!.id,
        server: SupabaseOpServer(client),
        store: FileOutbox(Directory('${temp.path}/$folder')),
        snapshotEvery: every,
        snapshotLag:
            0, // this page is tiny: fold right up to the newest operation
        snapshotRetry: Duration.zero,
      );
      final writer = engine('w', 5);
      await writer.open();
      for (var n = 0; n < 8; n++) {
        await writer.add(
          writer.newStroke(
            style: 'brush',
            color: 1,
            points: <OpPoint>[
              OpPoint(0.1 * n, 0.2, 0),
              OpPoint(0.1 * n, 0.4, 8),
            ],
          ),
        );
      }
      // Erase part of the first line, so the snapshot holds pieces and an erased marker.
      final first = writer.visible.first;
      await writer.add(
        writer.newErase(
          removed: <String>[first.id],
          pieces: <ErasePiece>[
            ErasePiece(
              id: writer.ids.next(),
              of: first.id,
              points: first.points.sublist(0, 1),
            ),
          ],
        ),
      );
      await writer.resume();
      final rows = await client
          .from('page_snapshots')
          .select('upto_seq')
          .eq('board_id', board);
      expect(rows, isNotEmpty, reason: 'the server kept a snapshot');

      final reader = engine('r', 100000);
      await reader.open();
      expect(reader.base, isNotEmpty, reason: 'opened from the snapshot');
      String key(List<PageItem> items) =>
          items.map((i) => '${i.id}:${i.points.length}').join('|');
      expect(key(reader.visible), key(writer.visible));
      await temp.delete(recursive: true);
    },
    skip: skip,
    timeout: const Timeout(Duration(seconds: 60)),
  );
}
