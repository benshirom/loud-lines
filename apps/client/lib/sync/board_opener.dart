// Opens a board for the signed-in person: the one picked in the board list, or, at start, the board
// remembered from last time (per user), so the app opens it at once and drawing offline works.
// Owns the per-user folder (outbox and remembered board) and building the live session.
// Used by app.dart and test_stack.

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

/// The board a user had open last time on this device.
class RememberedBoard {
  const RememberedBoard(this.id, this.name);

  final String id;
  final String name;
}

/// The folder of one user's unsent lines and remembered board. Each user has their own, so a
/// second person signing in on this device never sends (and loses) the first person's lines.
Directory userFolder(Directory root, String userId) =>
    Directory('${root.path}${Platform.pathSeparator}$userId');

File _rememberedFile(Directory root, String userId) =>
    File('${userFolder(root, userId).path}${Platform.pathSeparator}board.json');

/// The board [userId] had open last time, or null (none yet, or the file does not read).
Future<RememberedBoard?> rememberedBoard(Directory root, String userId) async {
  final file = _rememberedFile(root, userId);
  if (!file.existsSync()) return null;
  try {
    final saved = jsonDecode(await file.readAsString()) as Map;
    return RememberedBoard(saved['board'] as String, saved['name'] as String);
  } on Object {
    return null;
  }
}

/// Forgets the remembered board (after leaving it or being removed), so the next start shows the list.
Future<void> forgetBoard(Directory root, String userId) async {
  final file = _rememberedFile(root, userId);
  if (file.existsSync()) await file.delete();
}

/// Builds the live session for [boardId] (not started yet) and remembers it as this user's board.
/// Needs no network: the engine opens from the outbox and catches up when it can.
Future<OpenedBoard> openBoard(
  SupabaseClient client, {
  required Directory root,
  required String boardId,
  required String name,
}) async {
  final me = client.auth.currentUser?.id;
  if (me == null) throw StateError('not signed in');
  final folder = userFolder(root, me);
  await folder.create(recursive: true);
  await _rememberedFile(root, me).writeAsString(
    jsonEncode(<String, Object?>{'board': boardId, 'name': name}),
  );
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

/// A presence key for this run of the app (a restart simply joins again with a new key).
String _deviceId() {
  final random = Random.secure();
  return List<String>.generate(
    4,
    (_) => random.nextInt(1 << 32).toRadixString(16),
  ).join();
}
