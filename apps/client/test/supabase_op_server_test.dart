// Tests that the Supabase sync server turns "no server at all" into OfflineException for every call,
// so the engine keeps the outbox instead of failing. Uses a closed local port; needs no stack.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:loudlines/sync/board_op.dart';
import 'package:loudlines/sync/supabase_op_server.dart';
import 'package:loudlines/sync/sync_engine.dart';
import 'package:supabase/supabase.dart';

void main() {
  group('server answers', serverAnswers);
  // Port 9 (discard) is closed on a normal machine: the connection is refused at once.
  final server = SupabaseOpServer(
    SupabaseClient(
      'http://127.0.0.1:9',
      'no-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    ),
    timeout: const Duration(seconds: 5),
  );
  final op = BoardOp.stroke(
    id: 'x',
    pageId: 'p',
    authorId: 'me',
    style: 'brush',
    color: 0,
    points: const <OpPoint>[],
  );

  test('insert without a server is offline', () {
    expect(server.insert('b', op), throwsA(isA<OfflineException>()));
  });
  test('fetch without a server is offline', () {
    expect(server.fetchAfter('p', 0), throwsA(isA<OfflineException>()));
  });
  test('live page without a server is offline', () {
    expect(server.livePage('b'), throwsA(isA<OfflineException>()));
  });
  test('clear without a server is offline', () {
    expect(server.clearPage('b', 'p'), throwsA(isA<OfflineException>()));
  });
}

/// A tiny HTTP server that answers every request with [status] and [body].
Future<HttpServer> _answering(
  int status,
  String body, {
  String type = 'application/json',
}) async {
  final http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  http.listen((request) async {
    await request.drain<void>();
    request.response
      ..statusCode = status
      ..headers.set('content-type', type)
      ..write(body);
    await request.response.close();
  });
  return http;
}

/// The adapter pointed at [http], signed in as far as it knows.
SupabaseOpServer _against(HttpServer http) => SupabaseOpServer(
  SupabaseClient(
    'http://127.0.0.1:${http.port}',
    'key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  ),
  isSignedIn: () => true,
);

void serverAnswers() {
  final op = BoardOp.stroke(
    id: 'x',
    pageId: 'p',
    authorId: 'me',
    style: 'brush',
    color: 0,
    points: const <OpPoint>[],
  );

  // Reviewer (Phase 4): any unknown error used to count as "refused", which deletes the line.
  for (final (status, body, type) in <(int, String, String)>[
    (502, '<html>Bad Gateway</html>', 'text/html'),
    (
      503,
      '{"code":"PGRST000","message":"Could not connect"}',
      'application/json',
    ),
    (
      500,
      '{"code":"57014","message":"canceling statement due to statement timeout"}',
      'application/json',
    ),
  ]) {
    test(
      'a server error $status keeps the line (offline, not refused)',
      () async {
        final http = await _answering(status, body, type: type);
        addTearDown(() => http.close(force: true));
        await expectLater(
          _against(http).insert('b', op),
          throwsA(isA<OfflineException>()),
        );
      },
    );
  }

  for (final (status, body) in <(int, String)>[
    (
      403,
      '{"code":"42501","message":"new row violates row-level security policy"}',
    ),
    (400, '{"code":"P0001","message":"undo_not_own"}'),
  ]) {
    test('a known refusal $status is refused', () async {
      final http = await _answering(status, body);
      addTearDown(() => http.close(force: true));
      expect(
        (await _against(http).insert('b', op)).outcome,
        InsertOutcome.refused,
      );
    });
  }

  test('signed out: nothing is refused, the line waits', () async {
    final http = await _answering(
      403,
      '{"code":"42501","message":"permission denied"}',
    );
    addTearDown(() => http.close(force: true));
    final server = SupabaseOpServer(
      SupabaseClient(
        'http://127.0.0.1:${http.port}',
        'key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      ),
      isSignedIn: () => false,
    );
    await expectLater(server.insert('b', op), throwsA(isA<OfflineException>()));
  });
}
