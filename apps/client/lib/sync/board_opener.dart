// Opens "my board" for the signed-in person: the board they joined last, or a new one when they
// have none (until the board list screen, Phase 4 step 10; decision 0012). Without a network it
// opens the board remembered from the last time, so drawing offline works.
// Owns the per-user folder (outbox and remembered board) and building the live session.
// Used by app.dart.

import 'dart:convert';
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

/// The folder of one user's unsent lines and remembered board. Each user has their own, so a
/// second person signing in on this device never sends (and loses) the first person's lines.
Directory userFolder(Directory root, String userId) =>
    Directory('${root.path}${Platform.pathSeparator}$userId');

/// Finds or makes my board and builds its live session (not started yet).
/// [root] keeps each user's unsent lines across app restarts. Without a network the board from
/// last time is used; throws only when there is neither a network nor a remembered board.
Future<OpenedBoard> openMyBoard(
  SupabaseClient client, {
  required Directory root,
  required String newBoardName,
}) async {
  final me = client.auth.currentUser?.id;
  if (me == null) throw StateError('not signed in');
  final folder = userFolder(root, me);
  final remembered = File('${folder.path}${Platform.pathSeparator}board.json');
  String boardId;
  String name;
  try {
    (boardId, name) = await _findOrMakeBoard(client, me, newBoardName);
    await folder.create(recursive: true);
    await remembered.writeAsString(
      jsonEncode(<String, Object?>{'board': boardId, 'name': name}),
    );
  } on Object {
    if (!remembered.existsSync()) rethrow;
    final saved = jsonDecode(await remembered.readAsString()) as Map;
    boardId = saved['board'] as String;
    name = saved['name'] as String;
  }
  final engine = SyncEngine(
    boardId: boardId,
    me: me,
    server: SupabaseOpServer(client),
    store: FileOutbox(folder),
  );
  final link = SupabaseLiveLink(
    client: client,
    boardId: boardId,
    userId: me,
    deviceId: _deviceId(),
  );
  return OpenedBoard(LiveSession(engine: engine, link: link), name);
}

/// The board I joined last, or a new one; returns its id and name.
Future<(String, String)> _findOrMakeBoard(
  SupabaseClient client,
  String me,
  String newBoardName,
) async {
  final rows = await client
      .from('board_members')
      .select('board_id, joined_at, boards(name)')
      .eq('user_id', me)
      .order('joined_at', ascending: false)
      .limit(1);
  if (rows.isEmpty) {
    final id = await client.rpc<String>(
      'create_board',
      params: <String, Object?>{'p_name': newBoardName, 'p_kind': 'couple'},
    );
    return (id, newBoardName);
  }
  final row = rows.first;
  return (
    row['board_id'] as String,
    ((row['boards'] as Map?)?['name'] as String?) ?? newBoardName,
  );
}

/// A presence key for this run of the app (a restart simply joins again with a new key).
String _deviceId() {
  final random = Random.secure();
  return List<String>.generate(
    4,
    (_) => random.nextInt(1 << 32).toRadixString(16),
  ).join();
}
