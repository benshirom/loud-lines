// End-to-end check of the app's widget path on the local stack (Phase 5 step 4, decision 0015): Ada draws with
// the app's own sync engine; the app's WidgetPublisher paints, uploads and reports through SupabaseWidgetServer;
// the board-image function pushes to Bo's registered widget device. evals/widget_push.mjs runs this with the
// function served and a fake FCM, then checks that the fake FCM got the push for LL_BO_TOKEN.
// Usage: through node evals/widget_push.mjs only (needs LL_SUPABASE_URL, LL_SUPABASE_KEY, LL_BO_TOKEN).

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:loudlines/sync/board_directory.dart';
import 'package:loudlines/sync/board_op.dart';
import 'package:loudlines/sync/board_opener.dart';
import 'package:loudlines/widget/device_registration.dart';
import 'package:loudlines/widget/widget_host.dart';
import 'package:loudlines/widget/widget_publisher.dart';
import 'package:loudlines/widget/widget_server.dart';
import 'package:supabase/supabase.dart';

final String? _url = Platform.environment['LL_SUPABASE_URL'];
final String? _key = Platform.environment['LL_SUPABASE_KEY'];
final String? _boToken = Platform.environment['LL_BO_TOKEN'];

/// A widget host with a fixed push token and board list, recording my own shown images.
class _Host implements WidgetHost {
  _Host(this.token, this.boards);

  final String? token;
  final List<String> boards;
  final List<String> shown = <String>[];

  @override
  Future<void> showImage(
    String boardId,
    int pageNumber,
    int pageSeq,
    Uint8List png,
  ) async => shown.add('$pageNumber-$pageSeq');

  @override
  Future<String?> pushToken() async => token;

  @override
  Future<List<String>> widgetBoards() async => boards;

  @override
  Future<void> setBoards(List<(String, String)> boards) async {}

  @override
  Future<void> setServer(String url) async {}

  @override
  Future<void> clearAll() async {}

  @override
  Future<String?> takeOpenRequest() async => null;

  @override
  set onOpenBoard(void Function(String boardId)? handler) {}
}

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
Future<void> _until(bool Function() done, {int seconds = 30}) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (!done()) {
    if (DateTime.now().isAfter(end)) throw StateError('timed out');
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}

void main() {
  final skip = _url == null || _key == null || _boToken == null
      ? 'run through evals/widget_push.mjs'
      : null;

  // testWidgets with runAsync: painting the PNG needs the Flutter test binding and real time.
  testWidgets(
    'a line drawn in the app reaches the friend\'s widget device as a push',
    (tester) => tester.runAsync(() async {
      HttpOverrides.global = null;
      final temp = await Directory.systemTemp.createTemp('ll-widget-');
      final ada = await _guest('Ada');
      final bo = await _guest('Bo');
      final boardId = await SupabaseBoardDirectory(ada)
          .createBoard('Ours', 'couple');
      final invite = await SupabaseBoardDirectory(ada).createInvite(boardId);
      expect(
        (await SupabaseBoardDirectory(bo).join(invite.code)).status,
        JoinStatus.joined,
      );

      // Bo's phone registers with a widget for this board (as the app does after sign-in).
      final boDevice = await DeviceRegistration(
        server: SupabaseWidgetServer(bo),
        host: _Host(_boToken, <String>[boardId]),
        platform: 'android',
      ).sync();
      expect(boDevice, isNotNull);

      // Ada draws with the app's engine; her publisher sends the image after a short pause.
      final opened = await openBoard(
        ada,
        root: Directory('${temp.path}/a'),
        boardId: boardId,
        name: 'Ours',
      );
      final engine = opened.session.engine;
      await opened.session.start();
      final host = _Host(null, const <String>[]);
      final publisher = WidgetPublisher(
        engine: engine,
        server: SupabaseWidgetServer(ada),
        host: host,
        pause: const Duration(milliseconds: 300),
      )..start();
      await engine.add(
        engine.newStroke(
          style: 'brush',
          color: 0xFF000000,
          points: <OpPoint>[
            for (var i = 0; i < 20; i++) OpPoint(0.1 + i * 0.04, 0.5, i * 16),
          ],
        ),
      );
      try {
        await _until(() => engine.pending.isEmpty && !publisher.dirty);
      } on StateError {
        final server = SupabaseWidgetServer(ada);
        final path = '$boardId/widget/1-1.png';
        Future<String> probe(
          String name,
          Future<Object?> Function() call,
        ) async {
          try {
            final r = await call().timeout(const Duration(seconds: 10));
            return '$name ok $r';
          } on Object catch (e) {
            return '$name: $e';
          }
        }

        stdout.writeln(
          await probe('number', () => server.pageNumber(engine.pageId!)),
        );
        stdout.writeln(
          await probe(
            'upload',
            () => server.upload(path, Uint8List.fromList(<int>[1])),
          ),
        );
        stdout.writeln(
          await probe(
            'report',
            () async => (await server.report(
              boardId: boardId,
              pageId: engine.pageId!,
              pageSeq: 1,
              path: path,
            )).status,
          ),
        );
        fail(
          'not published: pending ${engine.pending.length}, dirty ${publisher.dirty}, '
          'lastSeq ${engine.lastSeq}, shown ${host.shown}',
        );
      }
      expect(host.shown, <String>[
        '1-1',
      ], reason: 'Ada\'s own widget got page 1, seq 1 at once');

      // The server keeps that image: Bo (a member) reads the newest image row.
      final row = await bo
          .from('board_images')
          .select('page_number, page_seq, path')
          .eq('board_id', boardId)
          .single();
      expect(row['page_seq'], 1);
      expect(row['path'], '$boardId/widget/1-1.png');
      // For the eval: which board the fake FCM must have seen.
      stdout.writeln('WIDGETBOARD $boardId');
      publisher.dispose();
      await opened.session.stop();
    }),
    skip: skip != null,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
