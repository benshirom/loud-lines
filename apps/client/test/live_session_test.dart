// Tests of LiveSession with a fake channel (reviewer, Phase 4): a board closed while it is still
// opening never joins or sends; a stored line's hint rides in the next batch; a broken batch from a
// friend is ignored without an error.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:loudlines/sync/board_op.dart';
import 'package:loudlines/sync/live_channel.dart';
import 'package:loudlines/sync/live_session.dart';
import 'package:loudlines/sync/sync_engine.dart';

import 'support/fake_op_server.dart';

/// A channel that records what is sent, with a switch for "someone else is here".
class FakeLiveLink implements LiveLink {
  final List<Map<String, Object?>> sent = <Map<String, Object?>>[];
  final StreamController<LiveMessage> incoming =
      StreamController<LiveMessage>.broadcast();
  bool joined = false;
  bool others = true;

  @override
  Future<void> join() async => joined = true;

  @override
  Future<void> leave() async => joined = false;

  @override
  bool get othersHere => joined && others;

  @override
  Set<String> get peopleHere => others ? <String>{'bo'} : <String>{};

  @override
  Stream<Set<String>> get presence => const Stream<Set<String>>.empty();

  @override
  Stream<LiveMessage> get messages => incoming.stream;

  @override
  void send(String event, Map<String, Object?> payload) => sent.add(payload);
}

/// An engine whose open() waits until [opened] completes, like a slow first sync.
class SlowOpenLink extends FakeLink {
  SlowOpenLink(super.server);

  final Completer<void> opened = Completer<void>();

  @override
  Future<String> livePage(String boardId) async {
    await opened.future;
    return super.livePage(boardId);
  }
}

LiveSession _session(OpServer server, FakeLiveLink link) => LiveSession(
  engine: SyncEngine(
    boardId: 'board',
    me: 'ada',
    server: server,
    store: MemoryOutbox(),
  ),
  link: link,
  batchEvery: const Duration(milliseconds: 20),
);

void main() {
  test('a board closed while still opening never joins or sends', () async {
    final server = SlowOpenLink(FakeServer('board'));
    final link = FakeLiveLink();
    final session = _session(server, link);
    final starting = session.start();
    await session.stop();
    server.opened.complete();
    await starting;
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(link.joined, isFalse);
    expect(link.sent, isEmpty);
  });

  test(
    'a stored line sends one batch with its end and the hint together',
    () async {
      final link = FakeLiveLink();
      final session = _session(FakeLink(FakeServer('board')), link);
      await session.start();
      session.down(const OpPoint(0.1, 0.1, 0), style: 'brush', color: 1);
      await session.up();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(link.sent, hasLength(1));
      expect(link.sent.single['op'], isNotNull);
      expect((link.sent.single['l']! as List).single, containsPair('e', true));
      await session.stop();
    },
  );

  test('a broken batch from a friend is ignored without an error', () async {
    final link = FakeLiveLink();
    final session = _session(FakeLink(FakeServer('board')), link);
    await session.start();
    link.incoming.add(
      const LiveMessage('pts', 'bo', <String, Object?>{'l': 'broken'}),
    );
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(session.ink.lines, isEmpty);
    await session.stop();
  });
}
