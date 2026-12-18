// Opens "my board" for the signed-in person: the board they joined last, or a new one when they
// have none (until the board list screen, Phase 4 step 10; decision 0012).
// Owns building the engine, outbox, live channel and live session for one board.
// Used by app.dart.

import 'dart:io';
import 'dart:math';

import 'package:supabase/supabase.dart';

import 'file_outbox.dart';
import 'live_channel.dart';
import 'live_session.dart';
import 'supabase_op_server.dart';
import 'sync_engine.dart';

/// A board ready to open: its live session and its name.
class OpenedBoard {
  const OpenedBoard(this.session, this.name);

  final LiveSession session;
  final String name;
}

/// Finds or makes my board and builds its live session (not started yet).
/// [outboxFolder] keeps unsent lines across app restarts. Throws when the server cannot be reached.
Future<OpenedBoard> openMyBoard(
  SupabaseClient client, {
  required Directory outboxFolder,
  required String newBoardName,
}) async {
  final me = client.auth.currentUser?.id;
  if (me == null) throw StateError('not signed in');
  final rows = await client
      .from('board_members')
      .select('board_id, joined_at, boards(name)')
      .eq('user_id', me)
      .order('joined_at', ascending: false)
      .limit(1);
  String boardId;
  String name;
  if (rows.isEmpty) {
    boardId = await client.rpc<String>(
      'create_board',
      params: <String, Object?>{'p_name': newBoardName, 'p_kind': 'couple'},
    );
    name = newBoardName;
  } else {
    final row = rows.first;
    boardId = row['board_id'] as String;
    name = ((row['boards'] as Map?)?['name'] as String?) ?? newBoardName;
  }
  final engine = SyncEngine(
    boardId: boardId,
    me: me,
    server: SupabaseOpServer(client),
    store: FileOutbox(outboxFolder),
  );
  final link = SupabaseLiveLink(
    client: client,
    boardId: boardId,
    userId: me,
    deviceId: _deviceId(),
  );
  return OpenedBoard(LiveSession(engine: engine, link: link), name);
}

/// A presence key for this run of the app (a restart simply joins again with a new key).
String _deviceId() {
  final random = Random.secure();
  return List<String>.generate(
    4,
    (_) => random.nextInt(1 << 32).toRadixString(16),
  ).join();
}
