// End-to-end checks against the local Supabase stack (decisions 0012, 0013): two guests, each with the
// app's own BoardModel opened by openBoard, draw and erase and the other board follows; invites, join,
// members, leave and remove, history pages, line style, texts and photos through the BoardDirectory.
// Runs only when LL_SUPABASE_URL and LL_SUPABASE_KEY are set (evals/board_screen.mjs sets them).
// Usage: flutter test test_stack   (from apps/client, local stack running)

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:loudlines/board/board_model.dart';

import 'dart:typed_data';

import 'package:loudlines/sync/board_directory.dart';
import 'package:loudlines/sync/board_op.dart';
import 'package:loudlines/sync/board_opener.dart';
import 'package:loudlines/sync/photo_store.dart';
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

      // A makes a board from the board list's service and invites B with a real code.
      final dirA = SupabaseBoardDirectory(clientA);
      final dirB = SupabaseBoardDirectory(clientB);
      final boardId = await dirA.createBoard('Our board', 'couple');
      final openedA = await openBoard(
        clientA,
        root: Directory('${temp.path}/a'),
        boardId: boardId,
        name: 'Our board',
      );
      final a = BoardModel(withFakeFriend: false);
      await a.attach(openedA.session, title: openedA.name);
      final invite = await dirA.createInvite(boardId);
      final joined = await dirB.join(invite.code);
      expect(joined.status, JoinStatus.joined);

      // B opens the board it just joined, by its name from B's board list.
      final listB = await dirB.myBoards();
      final openedB = await openBoard(
        clientB,
        root: Directory('${temp.path}/b'),
        boardId: joined.boardId!,
        name: listB.single.name,
      );
      expect(openedB.session.engine.boardId, boardId);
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

  test(
    'invites, join, members, leave, remove, history, style, text and photo on the local stack',
    () async {
      HttpOverrides.global = null;
      final temp = await Directory.systemTemp.createTemp('ll-people-');
      final clientA = await _guest('Ada');
      final clientB = await _guest('Bo');
      final clientC = await _guest('Cy');
      final dirA = SupabaseBoardDirectory(clientA);
      final dirB = SupabaseBoardDirectory(clientB);
      final dirC = SupabaseBoardDirectory(clientC);

      // Plan 1: one couple board. The list's plan line and the server agree.
      final before = await dirA.myPlan();
      expect(before.name, 'couple');
      expect(before.canCreate('couple'), isTrue);
      final board = await dirA.createBoard('Ours', 'couple');
      final after = await dirA.myPlan();
      expect(after.creatableKinds, isEmpty);
      await expectLater(
        dirA.createBoard('Second', 'couple'),
        throwsA(
          isA<BoardRefused>().having(
            (e) => e.code,
            'code',
            startsWith('plan_limit'),
          ),
        ),
      );

      // Invite: a real code; its link parses back to the code.
      final invite = await dirA.createInvite(board);
      expect(invite.code, matches(RegExp(r'^[A-Z2-9]{8}$')));
      expect(parseInviteCode(invite.link), invite.code);
      expect(
        (await dirA.createInvite(board)).code,
        invite.code,
        reason: 'opening the invite page again shows the same code',
      );
      expect(
        invite.expiresAt.difference(DateTime.now()).inDays,
        greaterThanOrEqualTo(6),
      );

      // Join: wrong code, right code, again, and a third person on a full couple board.
      expect((await dirB.join('AAAAAAAA')).status, JoinStatus.badCode);
      final joined = await dirB.join(invite.code);
      expect(joined.status, JoinStatus.joined);
      expect(joined.boardId, board);
      expect((await dirB.join(invite.code)).status, JoinStatus.alreadyMember);
      expect((await dirC.join(invite.code)).status, JoinStatus.boardFull);

      // The board list and the people page.
      final listA = await dirA.myBoards();
      expect(listA.single.memberCount, 2);
      expect(listA.single.isOwner, isTrue);
      expect(listA.single.writable, isTrue);
      final people = await dirB.members(board);
      expect(people.map((m) => m.name), <String>['Ada', 'Bo']);
      expect(people.first.isOwner, isTrue);
      expect(people.last.isMe, isTrue);
      await expectLater(
        dirB.removeMember(board, clientA.auth.currentUser!.id),
        throwsA(isA<BoardRefused>()),
      );

      // Line style is saved on the profile.
      await dirB.saveLineStyle('marker');
      expect(await dirB.lineStyle(), 'marker');

      // A puts a text and a photo on the board; B sees both, and downloads the photo.
      final openedA = await openBoard(
        clientA,
        root: Directory('${temp.path}/a'),
        boardId: board,
        name: 'Ours',
      );
      final a = BoardModel(withFakeFriend: false);
      await a.attach(
        openedA.session,
        title: openedA.name,
        photos: SupabasePhotoStore(clientA),
      );
      final png = Uint8List.fromList(
        base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
        ),
      );
      expect(a.addText('Hello', 0.05), isTrue);
      expect(await a.addPhoto(png, 1, 1), PhotoResult.done);
      final openedB = await openBoard(
        clientB,
        root: Directory('${temp.path}/b'),
        boardId: board,
        name: 'Ours',
      );
      final b = BoardModel(withFakeFriend: false);
      await b.attach(
        openedB.session,
        title: openedB.name,
        photos: SupabasePhotoStore(clientB),
      );
      await _until(() => b.extras.length == 2);
      final photoPath = b.extras.firstWhere((e) => e.path != null).path!;
      expect(photoPath, startsWith('$board/'));
      await _until(() => b.photoImages.containsKey(photoPath));

      // B erases A's text with the eraser (synced): gone on both; B's undo brings it back on both.
      final textBox = b.extras.firstWhere((e) => e.text != null).box;
      b
        ..pickEraser(Tool.eraseLine)
        ..down(textBox.center.dx, textBox.center.dy)
        ..up();
      expect(b.extras, hasLength(1));
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await _until(() => a.extras.length == 1);
      b.undo();
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await _until(() => a.extras.length == 2 && b.extras.length == 2);

      // A clears: the old page is in history, read-only, with the text and the photo.
      expect(await a.clearBoard(), ClearResult.done);
      await _until(() => a.extras.isEmpty);
      final pages = await dirB.history(board);
      expect(pages, hasLength(1));
      final items = await dirB.pageItems(pages.single.id);
      expect(
        items.map((i) => i.kind.name).toSet(),
        containsAll(<String>['text', 'photo']),
      );
      await a.detach();

      // The owner removes B while B's board is open: B loses the board, and the old code stops
      // working for everyone.
      expect(
        await dirA.removeMember(board, clientB.auth.currentUser!.id),
        isTrue,
      );
      // B's next line is refused for good: the board model counts it (the board page says so).
      await _draw(b, 0.2, 0.6, 0.3);
      await _until(() => b.refusedCount == 1);
      await b.detach();
      // Opening the removed board fails every time (the app then checks and shows the list).
      final again = await openBoard(
        clientB,
        root: Directory('${temp.path}/b'),
        boardId: board,
        name: 'Ours',
      );
      await expectLater(
        BoardModel(withFakeFriend: false).attach(again.session),
        throwsA(anything),
      );
      expect(await dirB.myBoards(), isEmpty);
      expect(await dirB.members(board), isEmpty);
      expect((await dirC.join(invite.code)).status, JoinStatus.badCode);

      // A new invite: C joins, then leaves. Then A, the last one, leaves: the board is gone.
      final second = await dirA.createInvite(board);
      expect((await dirC.join(second.code)).status, JoinStatus.joined);
      await dirC.leave(board);
      expect(await dirC.myBoards(), isEmpty);
      await dirA.leave(board);
      expect(await dirA.myBoards(), isEmpty);
      expect((await dirA.myPlan()).canCreate('couple'), isTrue);

      await temp.delete(recursive: true);
    },
    skip: skip,
    timeout: const Timeout(Duration(seconds: 90)),
  );
}
