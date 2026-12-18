// A fake live channel for tests: records what is sent and lets a test play messages and presence.
// Used by live_session_test.dart and board_sync_test.dart.

import 'dart:async';

import 'package:loudlines/sync/live_channel.dart';

/// A channel that records what is sent, with a switch for "someone else is here".
class FakeLiveLink implements LiveLink {
  final List<Map<String, Object?>> sent = <Map<String, Object?>>[];
  final StreamController<LiveMessage> incoming =
      StreamController<LiveMessage>.broadcast();
  final StreamController<Set<String>> people =
      StreamController<Set<String>>.broadcast();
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
  Stream<Set<String>> get presence => people.stream;

  @override
  Stream<LiveMessage> get messages => incoming.stream;

  @override
  void send(String event, Map<String, Object?> payload) => sent.add(payload);
}
