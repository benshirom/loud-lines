// Tests that the Supabase sync server turns "no server at all" into OfflineException for every call,
// so the engine keeps the outbox instead of failing. Uses a closed local port; needs no stack.

import 'package:flutter_test/flutter_test.dart';
import 'package:loudlines/sync/board_op.dart';
import 'package:loudlines/sync/supabase_op_server.dart';
import 'package:loudlines/sync/sync_engine.dart';
import 'package:supabase/supabase.dart';

void main() {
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
