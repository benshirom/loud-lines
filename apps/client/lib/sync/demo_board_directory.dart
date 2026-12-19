// A pretend board directory held in memory: the demo path (no server) and widget tests use it, so
// the board list, invite, join, members and history screens can be shown without a network.
// Owns fake boards, members, invites and history only; nothing leaves the device.
// Used by app.dart in the demo, and by tests.

import 'dart:async';

import 'board_directory.dart';
import 'page_state.dart';
import 'sync_engine.dart';

/// [BoardDirectory] with fake data. Set [offline] to make every call fail like a lost network,
/// and [refuseWith] to make the next call fail with that refusal code.
class DemoBoardDirectory implements BoardDirectory {
  DemoBoardDirectory({
    List<BoardSummary>? boards,
    PlanInfo? plan,
    Map<String, List<Member>>? members,
    Map<String, List<HistoryPage>>? history,
    this.validCode = 'K7Q4M2HX',
  }) : boards = boards ?? <BoardSummary>[demoBoard],
       plan = plan ?? demoPlan,
       // Copies, so removing a member never touches the const demo list.
       _members = <String, List<Member>>{
         for (final e
             in (members ?? <String, List<Member>>{demoBoard.id: demoMembers})
                 .entries)
           e.key: List<Member>.of(e.value),
       },
       _history =
           history ?? <String, List<HistoryPage>>{demoBoard.id: demoHistory};

  /// The demo's one board.
  static const BoardSummary demoBoard = BoardSummary(
    id: 'demo-board',
    name: 'Our board',
    kind: 'couple',
    isOwner: true,
    memberCount: 2,
    memberLimit: 2,
    writable: true,
  );

  /// Plan 1: one couple board.
  static const PlanInfo demoPlan = PlanInfo(
    name: 'couple',
    totalCap: 1,
    kinds: <String, KindLimit>{
      'couple': KindLimit(maxBoards: 1, maxMembers: 2),
    },
    ownedByKind: <String, int>{'couple': 1},
  );

  static const List<Member> demoMembers = <Member>[
    Member(userId: 'me', name: 'Ben', isOwner: true, isMe: true),
    Member(userId: 'friend', name: 'Omer', isOwner: false, isMe: false),
  ];

  static final List<HistoryPage> demoHistory = <HistoryPage>[
    HistoryPage(
      id: 'page-1',
      number: 1,
      clearedAt: DateTime(2026, 12, 17, 21, 30),
    ),
  ];

  List<BoardSummary> boards;
  PlanInfo plan;
  final Map<String, List<Member>> _members;
  final Map<String, List<HistoryPage>> _history;

  /// The one code that joins (any other is a bad code).
  final String validCode;
  bool offline = false;
  String? refuseWith;

  /// Calls made, for tests: for example 'leave demo-board'.
  final List<String> calls = <String>[];

  @override
  String get me => 'me';

  /// Waits a moment like a network, then fails if asked to.
  Future<void> _trip(String call) async {
    calls.add(call);
    await Future<void>.delayed(Duration.zero);
    if (offline) throw const OfflineException('demo offline');
    final refusal = refuseWith;
    if (refusal != null) {
      refuseWith = null;
      throw BoardRefused(refusal);
    }
  }

  @override
  Future<List<BoardSummary>> myBoards() async {
    await _trip('myBoards');
    return List<BoardSummary>.of(boards);
  }

  @override
  Future<PlanInfo> myPlan() async {
    await _trip('myPlan');
    return plan;
  }

  @override
  Future<String> createBoard(String name, String kind) async {
    await _trip('createBoard $name $kind');
    if (!plan.canCreate(kind)) throw const BoardRefused('plan_limit_total');
    final id = 'demo-${boards.length + 1}';
    boards = <BoardSummary>[
      BoardSummary(
        id: id,
        name: name,
        kind: kind,
        isOwner: true,
        memberCount: 1,
        memberLimit: plan.kinds[kind]!.maxMembers,
        writable: true,
      ),
      ...boards,
    ];
    plan = PlanInfo(
      name: plan.name,
      totalCap: plan.totalCap,
      kinds: plan.kinds,
      ownedByKind: <String, int>{
        ...plan.ownedByKind,
        kind: (plan.ownedByKind[kind] ?? 0) + 1,
      },
    );
    return id;
  }

  @override
  Future<void> pickEditable(String boardId) => _trip('pickEditable $boardId');

  @override
  Future<InviteCode> createInvite(String boardId) async {
    await _trip('createInvite $boardId');
    return InviteCode(validCode, DateTime.now().add(const Duration(days: 7)));
  }

  @override
  Future<InviteCode> replaceInvite(String boardId, String oldCode) async {
    await _trip('replaceInvite $boardId $oldCode');
    return InviteCode(validCode, DateTime.now().add(const Duration(days: 7)));
  }

  @override
  Future<JoinResult> join(String code) async {
    await _trip('join $code');
    if (code != validCode) return const JoinResult(JoinStatus.badCode);
    return JoinResult(JoinStatus.joined, boards.first.id);
  }

  @override
  Future<List<Member>> members(String boardId) async {
    await _trip('members $boardId');
    return List<Member>.of(_members[boardId] ?? const <Member>[]);
  }

  @override
  Future<void> leave(String boardId) async {
    await _trip('leave $boardId');
    boards = <BoardSummary>[
      for (final b in boards)
        if (b.id != boardId) b,
    ];
  }

  @override
  Future<bool> removeMember(String boardId, String userId) async {
    await _trip('removeMember $boardId $userId');
    final list = _members[boardId];
    if (list == null) return false;
    final before = list.length;
    list.removeWhere((m) => m.userId == userId);
    return list.length < before;
  }

  /// The people I blocked and the reports I sent, for tests.
  final List<String> blocked = <String>[];
  final List<(String, String?)> reports = <(String, String?)>[];

  @override
  Future<int> blockPerson(String userId) async {
    await _trip('blockPerson $userId');
    blocked.add(userId);
    var left = 0;
    for (final board in boards.where((b) => b.isOwner)) {
      final list = _members[board.id];
      if (list == null) continue;
      final before = list.length;
      list.removeWhere((m) => m.userId == userId);
      left += before - list.length;
    }
    return left;
  }

  @override
  Future<void> report(String boardId, {String? userId}) async {
    await _trip('report $boardId $userId');
    reports.add((boardId, userId));
  }

  @override
  Future<List<HistoryPage>> history(String boardId) async {
    await _trip('history $boardId');
    return List<HistoryPage>.of(_history[boardId] ?? const <HistoryPage>[]);
  }

  @override
  Future<List<PageItem>> pageItems(String pageId) async {
    await _trip('pageItems $pageId');
    return const <PageItem>[];
  }

  String _style = 'brush';

  @override
  Future<String> lineStyle() async {
    await _trip('lineStyle');
    return _style;
  }

  @override
  Future<void> saveLineStyle(String key) async {
    await _trip('saveLineStyle $key');
    _style = key;
  }
}
