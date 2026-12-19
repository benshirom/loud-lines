// The sync engine's server on Supabase: inserts and fetches operations, finds the live page, clears,
// and reads and writes page snapshots.
// Owns turning Supabase answers into the engine's words (stored, duplicate, page closed, refused,
// offline). Pure Dart (package:supabase), so the SYNC-3 device script can use it without Flutter.
// Used by the board model in the app and by tool/sync3_device.dart.

import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' show ClientException;
import 'package:supabase/supabase.dart';

import 'board_op.dart';
import 'page_state.dart';
import 'sync_engine.dart';

/// [OpServer] over the Data API, with RLS deciding what the signed-in user may do.
class SupabaseOpServer implements OpServer {
  SupabaseOpServer(
    this.client, {
    this.timeout = const Duration(seconds: 10),
    bool Function()? isSignedIn,
  }) : isSignedIn = isSignedIn ?? (() => client.auth.currentSession != null);

  final SupabaseClient client;

  /// Whether a user is signed in. Signed out, the API answers as anon and refuses everything,
  /// which must never empty the outbox.
  final bool Function() isSignedIn;

  /// A call that takes longer counts as offline; the outbox keeps the operation.
  final Duration timeout;

  static const String _columns = 'id,page_id,author_id,kind,payload,page_seq';

  @override
  Future<InsertResult> insert(String boardId, BoardOp op) async {
    if (!isSignedIn()) throw const OfflineException('signed out');
    try {
      final row = await _guard(
        () => client
            .from('operations')
            .insert(op.toInsertRow(boardId))
            .select('page_seq')
            .single(),
      );
      return InsertResult(
        InsertOutcome.stored,
        (row['page_seq'] as num).toInt(),
      );
    } on PostgrestException catch (e) {
      if (e.code == '23505') return const InsertResult(InsertOutcome.duplicate);
      if (e.message == 'page_closed') {
        return const InsertResult(InsertOutcome.pageClosed);
      }
      if (!isSignedIn() || _isAuthProblem(e)) {
        throw OfflineException('sign-in expired: ${e.code}');
      }
      if (_isPermanentRefusal(e)) {
        return const InsertResult(InsertOutcome.refused);
      }
      // Anything else (a gateway error, a time-out, a restart) may pass: keep the line and retry.
      throw OfflineException('server error ${e.code}: ${e.message}');
    }
  }

  @override
  Future<List<BoardOp>> fetchAfter(
    String pageId,
    int afterSeq, {
    int limit = 1000,
  }) async {
    final rows = await _read(
      () => client
          .from('operations')
          .select(_columns)
          .eq('page_id', pageId)
          .gt('page_seq', afterSeq)
          .order(
            'page_seq',
            ascending: true,
          ) // the client's default is descending
          .limit(limit),
    );
    return <BoardOp>[for (final row in rows) BoardOp.fromRow(row)];
  }

  @override
  Future<String> livePage(String boardId) async {
    final rows = await _read(
      () => client
          .from('pages')
          .select('id')
          .eq('board_id', boardId)
          .isFilter('cleared_at', null)
          .limit(1),
    );
    if (rows.isEmpty) {
      throw StateError(
        'no live page: not a member of board $boardId, or it was deleted',
      );
    }
    return rows.first['id'] as String;
  }

  @override
  Future<String> clearPage(String boardId, String pageId) => _read(
    () => client.rpc<String>(
      'clear_page',
      params: <String, Object?>{'p_board_id': boardId, 'p_page_id': pageId},
    ),
  );

  @override
  Future<PageSnapshot?> latestSnapshot(String pageId) async {
    final rows = await _read(
      () => client
          .from('page_snapshots')
          .select('upto_seq, items')
          .eq('page_id', pageId)
          .order('upto_seq', ascending: false)
          .limit(1),
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    // Any member can write a snapshot, and a newer app may write kinds this one does not know: a
    // snapshot that does not read is ignored, and the page opens from all its operations instead.
    try {
      return PageSnapshot((row['upto_seq'] as num).toInt(), <PageItem>[
        for (final item in row['items'] as List)
          PageItem.fromJson(Map<String, Object?>.from(item as Map)),
      ]);
    } on Object {
      return null;
    }
  }

  @override
  Future<Set<String>> knownIds(String pageId, List<String> ids) async {
    final rows = await _read(
      () => client
          .from('operations')
          .select('id')
          .eq('page_id', pageId)
          .inFilter('id', ids),
    );
    return <String>{for (final row in rows) row['id'] as String};
  }

  @override
  Future<bool> saveSnapshot(String pageId, int uptoSeq, List<PageItem> items) =>
      _read(
        () => client.rpc<bool>(
          'save_snapshot',
          params: <String, Object?>{
            'p_page_id': pageId,
            'p_upto_seq': uptoSeq,
            'p_items': <Map<String, Object?>>[
              for (final i in items) i.toJson(),
            ],
          },
        ),
      );

  /// A read: every server error counts as offline (tried again later); reading changes nothing.
  Future<T> _read<T>(Future<T> Function() call) async {
    try {
      return await _guard(call);
    } on PostgrestException catch (e) {
      throw OfflineException('read failed ${e.code}: ${e.message}');
    }
  }

  /// Runs [call] with the timeout, turning network failures into [OfflineException].
  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call().timeout(timeout);
    } on TimeoutException {
      throw const OfflineException('timeout');
    } on SocketException catch (e) {
      throw OfflineException('socket: ${e.message}');
    } on HttpException catch (e) {
      throw OfflineException('http: ${e.message}');
    } on ClientException catch (e) {
      throw OfflineException('client: ${e.message}');
    }
  }

  /// Refusals that will never pass on a retry, so the line leaves the outbox (the board page says so
  /// and the app checks the board again; decision 0013):
  /// not allowed (RLS, view-only board, not a member), a broken row, or a rule of decision 0011.
  /// Only these: an unknown error must never delete a line (reviewer, Phase 4).
  static bool _isPermanentRefusal(PostgrestException e) {
    const codes = <String>{
      '42501',
      '23514',
      '23502',
      '23503',
      '22P02',
      '22023',
    };
    const rules = <String>{
      'undo_not_own',
      'undo_too_old',
      'photo_outside_board',
      'clear_through_function',
    };
    return codes.contains(e.code) ||
        (e.code == 'P0001' && rules.contains(e.message));
  }

  /// An expired or missing token: the app refreshes it and tries again later.
  static bool _isAuthProblem(PostgrestException e) =>
      e.code == 'PGRST301' || e.code == 'PGRST303' || e.code == '401';
}
