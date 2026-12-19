// The boards around the open board: my board list with plan limits and view-only state, making
// boards, invites, joining by code, members, leaving and removing, history pages and my line style.
// Owns every call to these server functions (decision 0011) and the words the screens get back.
// Pure Dart (package:supabase) so test_stack can use it. Used by app.dart and the step 10 screens.

import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' show ClientException;
import 'package:supabase/supabase.dart';

import 'board_op.dart';
import 'page_state.dart';
import 'supabase_op_server.dart';
import 'sync_engine.dart';

/// One board in my list.
class BoardSummary {
  const BoardSummary({
    required this.id,
    required this.name,
    required this.kind,
    required this.isOwner,
    required this.memberCount,
    required this.memberLimit,
    required this.writable,
  });

  final String id;
  final String name;

  /// couple, group or open.
  final String kind;
  final bool isOwner;
  final int memberCount;
  final int memberLimit;

  /// False when the owner's plan does not cover this board: members read it but cannot add.
  final bool writable;
}

/// What one board kind allows on a plan.
class KindLimit {
  const KindLimit({required this.maxBoards, required this.maxMembers});

  final int maxBoards;
  final int maxMembers;
}

/// My plan and how much of it my own boards use.
class PlanInfo {
  const PlanInfo({
    required this.name,
    required this.totalCap,
    required this.kinds,
    required this.ownedByKind,
  });

  /// couple, couple_and_friends or open.
  final String name;

  /// Most boards I may own in all.
  final int totalCap;

  /// Kinds my plan allows, in the plan's order (smallest boards first).
  final Map<String, KindLimit> kinds;

  /// How many boards of each kind I own now.
  final Map<String, int> ownedByKind;

  int get ownedTotal => ownedByKind.values.fold(0, (a, b) => a + b);

  /// True when I may make one more board of [kind]. The server checks again (PLAN-1).
  bool canCreate(String kind) {
    final limit = kinds[kind];
    if (limit == null) return false;
    return (ownedByKind[kind] ?? 0) < limit.maxBoards && ownedTotal < totalCap;
  }

  /// Kinds I may still make a board of.
  List<String> get creatableKinds => <String>[
    for (final kind in kinds.keys)
      if (canCreate(kind)) kind,
  ];
}

/// An invite code and its link.
class InviteCode {
  const InviteCode(this.code, this.expiresAt);

  /// 8 letters and digits without look-alikes.
  final String code;
  final DateTime expiresAt;

  /// The link to send. The web form (loudlines.app/j/CODE) waits for the domain (Gate B).
  String get link => 'loudlines://join/$code';
}

/// What a join try did (join_board's status).
enum JoinStatus {
  joined,
  alreadyMember,
  badCode,
  boardFull,
  boardViewOnly,
  tooManyTries,
}

/// A join answer: the status, and the board when there is one.
class JoinResult {
  const JoinResult(this.status, [this.boardId]);

  final JoinStatus status;
  final String? boardId;

  /// True when the board is mine to open now.
  bool get canOpen =>
      status == JoinStatus.joined || status == JoinStatus.alreadyMember;
}

/// One person on a board.
class Member {
  const Member({
    required this.userId,
    required this.name,
    required this.isOwner,
    required this.isMe,
  });

  final String userId;
  final String name;
  final bool isOwner;
  final bool isMe;
}

/// A cleared page in the board's history (read-only).
class HistoryPage {
  const HistoryPage({
    required this.id,
    required this.number,
    required this.clearedAt,
  });

  final String id;
  final int number;
  final DateTime clearedAt;
}

/// A refusal the server gave on purpose, by its code (for example plan_limit_total, board_view_only,
/// too_many_invites, not_owner, not_member). Screens turn the code into words.
class BoardRefused implements Exception {
  const BoardRefused(this.code);

  final String code;

  @override
  String toString() => 'BoardRefused: $code';
}

/// Turns a code typed or pasted by a person into an invite code: accepts a whole link, spaces,
/// dashes and small letters. Returns null when it cannot be a code.
String? parseInviteCode(String input) {
  var text = input.trim().toUpperCase();
  while (text.endsWith('/')) {
    text = text.substring(0, text.length - 1);
  }
  final slash = text.lastIndexOf('/');
  if (slash >= 0) text = text.substring(slash + 1);
  text = text.replaceAll(RegExp(r'[\s\-]'), '');
  return RegExp(r'^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{8}$').hasMatch(text)
      ? text
      : null;
}

/// The server side of the board screens. Every method throws [OfflineException] without a network
/// and [BoardRefused] for a known refusal.
abstract class BoardDirectory {
  /// My user id.
  String get me;

  /// Boards I belong to, most recently joined first.
  Future<List<BoardSummary>> myBoards();

  /// My plan and how much of it I use.
  Future<PlanInfo> myPlan();

  /// Makes a board of [kind] that I own; returns its id.
  Future<String> createBoard(String name, String kind);

  /// The owner keeps [boardId] editable (after a downgrade).
  Future<void> pickEditable(String boardId);

  /// An invite for [boardId]: my newest open one that still works for more than a day, else a new
  /// one (server function current_invite). So opening the invite page does not use up the 20 open
  /// invites per board (reviewer M4), and a code the server revoked is never shown.
  Future<InviteCode> createInvite(String boardId);

  /// Revokes [oldCode] and makes a new invite for [boardId] ("New code").
  Future<InviteCode> replaceInvite(String boardId, String oldCode);

  /// Tries to join with [code] (already parsed with [parseInviteCode]).
  Future<JoinResult> join(String code);

  /// People on [boardId], the owner first.
  Future<List<Member>> members(String boardId);

  /// I leave [boardId] (an owner hands it on; the last one leaving deletes it).
  Future<void> leave(String boardId);

  /// The owner removes [userId] from [boardId]; all open invites stop working.
  Future<bool> removeMember(String boardId, String userId);

  /// I block [userId] (someone on one of my boards): they leave the boards I own and cannot join
  /// them again. Returns how many of my boards they left (decision 0016).
  Future<int> blockPerson(String userId);

  /// I report [boardId] to the Loud Lines team, and with [userId] one person on it. An open report
  /// lets the team open the board's content (decision 0016).
  Future<void> report(String boardId, {String? userId});

  /// Cleared pages of [boardId], newest first.
  Future<List<HistoryPage>> history(String boardId);

  /// What a page shows (its newest snapshot plus later operations), for read-only viewing.
  Future<List<PageItem>> pageItems(String pageId);

  /// My saved line style key (brush, fineLiner or marker).
  Future<String> lineStyle();

  /// Saves my line style key.
  Future<void> saveLineStyle(String key);
}

/// [BoardDirectory] on Supabase; RLS and the server functions decide what is allowed.
class SupabaseBoardDirectory implements BoardDirectory {
  SupabaseBoardDirectory(
    this.client, {
    this.timeout = const Duration(seconds: 10),
  });

  final SupabaseClient client;
  final Duration timeout;

  @override
  String get me =>
      client.auth.currentUser?.id ?? (throw StateError('not signed in'));

  @override
  Future<List<BoardSummary>> myBoards() => _call(() async {
    final mine = await client
        .from('board_members')
        .select('board_id, role, joined_at, boards(name, kind, member_limit)')
        .eq('user_id', me)
        .order('joined_at', ascending: false);
    if (mine.isEmpty) return const <BoardSummary>[];
    final ids = <String>[for (final row in mine) row['board_id'] as String];
    // RLS lets me read the member rows of my boards, so I can count them.
    final everyone = await client
        .from('board_members')
        .select('board_id')
        .inFilter('board_id', ids);
    final counts = <String, int>{};
    for (final row in everyone) {
      final id = row['board_id'] as String;
      counts[id] = (counts[id] ?? 0) + 1;
    }
    final writable = await Future.wait(<Future<bool>>[
      for (final id in ids)
        client.rpc<bool>(
          'can_write_board',
          params: <String, Object?>{'p_board_id': id},
        ),
    ]);
    return <BoardSummary>[
      for (var i = 0; i < mine.length; i++)
        BoardSummary(
          id: ids[i],
          name: ((mine[i]['boards'] as Map?)?['name'] as String?) ?? '',
          kind: ((mine[i]['boards'] as Map?)?['kind'] as String?) ?? 'couple',
          isOwner: mine[i]['role'] == 'owner',
          memberCount: counts[ids[i]] ?? 1,
          memberLimit:
              ((mine[i]['boards'] as Map?)?['member_limit'] as num?)?.toInt() ??
              2,
          writable: writable[i],
        ),
    ];
  });

  @override
  Future<PlanInfo> myPlan() => _call(() async {
    final assigned = await client
        .from('plan_assignments')
        .select('plan_id')
        .eq('user_id', me)
        .maybeSingle();
    final planId = (assigned?['plan_id'] as num?)?.toInt() ?? 1;
    final plan = await client
        .from('plans')
        .select('name, max_boards_total')
        .eq('id', planId)
        .single();
    final kinds = await client
        .from('plan_board_kinds')
        .select('kind, max_boards, max_members')
        .eq('plan_id', planId)
        .order('max_members');
    final owned = await client.from('boards').select('kind').eq('owner_id', me);
    final ownedByKind = <String, int>{};
    for (final row in owned) {
      final kind = row['kind'] as String;
      ownedByKind[kind] = (ownedByKind[kind] ?? 0) + 1;
    }
    return PlanInfo(
      name: plan['name'] as String,
      totalCap: (plan['max_boards_total'] as num).toInt(),
      kinds: <String, KindLimit>{
        for (final row in kinds)
          row['kind'] as String: KindLimit(
            maxBoards: (row['max_boards'] as num).toInt(),
            maxMembers: (row['max_members'] as num).toInt(),
          ),
      },
      ownedByKind: ownedByKind,
    );
  });

  @override
  Future<String> createBoard(String name, String kind) => _call(
    () => client.rpc<String>(
      'create_board',
      params: <String, Object?>{'p_name': name, 'p_kind': kind},
    ),
  );

  @override
  Future<void> pickEditable(String boardId) => _call(
    () => client.rpc<void>(
      'pick_editable_board',
      params: <String, Object?>{'p_board_id': boardId},
    ),
  );

  @override
  Future<InviteCode> createInvite(String boardId) =>
      _invite('current_invite', boardId);

  @override
  Future<InviteCode> replaceInvite(String boardId, String oldCode) async {
    await _call(
      () => client.rpc<bool>(
        'revoke_invite',
        params: <String, Object?>{'p_code': oldCode},
      ),
    );
    return _invite('create_invite', boardId);
  }

  /// Calls [function] (current_invite or create_invite) and reads the code it returns.
  Future<InviteCode> _invite(String function, String boardId) =>
      _call(() async {
        final rows = await client.rpc<List<dynamic>>(
          function,
          params: <String, Object?>{'p_board_id': boardId},
        );
        final row = rows.first as Map;
        return InviteCode(
          row['code'] as String,
          DateTime.parse(row['expires_at'] as String),
        );
      });

  @override
  Future<JoinResult> join(String code) => _call(() async {
    final answer = await client.rpc<Map<String, dynamic>>(
      'join_board',
      params: <String, Object?>{'p_code': code},
    );
    final status = switch (answer['status']) {
      'joined' => JoinStatus.joined,
      'already_member' => JoinStatus.alreadyMember,
      'board_full' => JoinStatus.boardFull,
      'board_view_only' => JoinStatus.boardViewOnly,
      'too_many_tries' => JoinStatus.tooManyTries,
      _ => JoinStatus.badCode,
    };
    return JoinResult(status, answer['board_id'] as String?);
  });

  @override
  Future<List<Member>> members(String boardId) => _call(() async {
    final rows = await client
        .from('board_members')
        .select('user_id, role, joined_at')
        .eq('board_id', boardId)
        .order('joined_at');
    final ids = <String>[for (final row in rows) row['user_id'] as String];
    // board_members points at auth.users, not profiles, so names come in a second read.
    final names = ids.isEmpty
        ? const <Map<String, dynamic>>[]
        : await client
              .from('profiles')
              .select('id, display_name')
              .inFilter('id', ids);
    final nameOf = <String, String>{
      for (final row in names)
        row['id'] as String: row['display_name'] as String,
    };
    final list = <Member>[
      for (final row in rows)
        Member(
          userId: row['user_id'] as String,
          name: nameOf[row['user_id']] ?? '',
          isOwner: row['role'] == 'owner',
          isMe: row['user_id'] == me,
        ),
    ];
    // Owner first, then by joined time (List.sort is not stable, so no sort here): the people
    // page names the next one as the heir when the owner leaves.
    return <Member>[
      ...list.where((m) => m.isOwner),
      ...list.where((m) => !m.isOwner),
    ];
  });

  @override
  Future<void> leave(String boardId) => _call(
    () => client.rpc<void>(
      'leave_board',
      params: <String, Object?>{'p_board_id': boardId},
    ),
  );

  @override
  Future<bool> removeMember(String boardId, String userId) => _call(
    () => client.rpc<bool>(
      'remove_member',
      params: <String, Object?>{'p_board_id': boardId, 'p_user_id': userId},
    ),
  );

  @override
  Future<int> blockPerson(String userId) => _call(
    () => client.rpc<int>(
      'block_person',
      params: <String, Object?>{'p_user_id': userId},
    ),
  );

  @override
  Future<void> report(String boardId, {String? userId}) => _call(
    () => client.rpc<String>(
      'report_content',
      params: <String, Object?>{
        'p_board_id': boardId,
        'p_page_id': null,
        'p_user_id': userId,
        'p_note': null,
      },
    ),
  );

  @override
  Future<List<HistoryPage>> history(String boardId) => _call(() async {
    final rows = await client
        .from('pages')
        .select('id, number, cleared_at')
        .eq('board_id', boardId)
        .not('cleared_at', 'is', null)
        .order('number', ascending: false);
    return <HistoryPage>[
      for (final row in rows)
        HistoryPage(
          id: row['id'] as String,
          number: (row['number'] as num).toInt(),
          clearedAt: DateTime.parse(row['cleared_at'] as String),
        ),
    ];
  });

  @override
  Future<List<PageItem>> pageItems(String pageId) async {
    // The same reads as the engine: newest snapshot, then every operation after it.
    final server = SupabaseOpServer(client, timeout: timeout);
    final snapshot = await server.latestSnapshot(pageId);
    final ops = <BoardOp>[];
    var after = snapshot?.uptoSeq ?? 0;
    while (true) {
      final batch = await server.fetchAfter(pageId, after, limit: 500);
      ops.addAll(batch);
      if (batch.length < 500) break;
      after = batch.last.pageSeq ?? after;
    }
    return PageState.visible(ops, base: snapshot?.items ?? const <PageItem>[]);
  }

  @override
  Future<String> lineStyle() => _call(() async {
    final row = await client
        .from('profiles')
        .select('line_style')
        .eq('id', me)
        .maybeSingle();
    return (row?['line_style'] as String?) ?? 'brush';
  });

  @override
  Future<void> saveLineStyle(String key) => _call(
    () => client
        .from('profiles')
        .update(<String, Object?>{'line_style': key})
        .eq('id', me),
  );

  /// Runs [call] with the timeout: network trouble becomes [OfflineException], a refusal with a
  /// known code [BoardRefused]; anything else is passed on.
  Future<T> _call<T>(Future<T> Function() call) async {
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
    } on PostgrestException catch (e) {
      // Our functions raise their reason as the message; RLS and grants give 42501.
      if (e.code == 'P0001' || e.code == '42501') {
        throw BoardRefused(
          e.code == '42501' && !_isWord(e.message) ? 'not_allowed' : e.message,
        );
      }
      rethrow;
    }
  }

  /// True for a reason word like plan_limit_total (not a sentence from Postgres).
  static bool _isWord(String text) => RegExp(r'^[a-z_]+$').hasMatch(text);
}
