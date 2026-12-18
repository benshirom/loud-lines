// The board's live channel: who else is here (presence), live point batches and "new operation"
// hints (sync rules 5, 8, 9; decision 0004). Private Supabase Realtime topic "board:<id>"; the
// Phase 3 policies on realtime.messages let only members join, send and receive.
// Owns the one channel of one board. Pure Dart (package:supabase). Used by live_session.dart.

import 'dart:async';

import 'package:supabase/supabase.dart';

/// One message from another device on the board.
class LiveMessage {
  const LiveMessage(this.event, this.from, this.payload);

  /// 'pts': live points, maybe with a "new operation" hint inside (live_points.dart).
  final String event;

  /// The sender's user id, as the sender wrote it (good enough for drawing; the database is the truth).
  final String from;
  final Map<String, Object?> payload;
}

/// The small interface the app needs, so the service can be replaced (sync rule 8).
abstract class LiveLink {
  /// Joins the board and says "I am here".
  Future<void> join();

  /// Leaves the board.
  Future<void> leave();

  /// True while at least one other device is on the board.
  bool get othersHere;

  /// User ids of the other people here now.
  Set<String> get peopleHere;

  /// Fires when someone comes or goes.
  Stream<Set<String>> get presence;

  /// Messages from other devices.
  Stream<LiveMessage> get messages;

  /// Sends one message to the others (fire and forget: live data may be lost).
  void send(String event, Map<String, Object?> payload);
}

/// [LiveLink] on Supabase Realtime: Presence for "who is here", Broadcast for messages.
class SupabaseLiveLink implements LiveLink {
  SupabaseLiveLink({
    required this.client,
    required this.boardId,
    required this.userId,
    required this.deviceId,
  });

  final SupabaseClient client;
  final String boardId;
  final String userId;

  /// This app install; the presence key, so my other devices count as "others" too
  /// (decision 0004: my line also shows live on my own second device).
  final String deviceId;

  static const List<String> _events = <String>['pts'];

  final StreamController<LiveMessage> _messages =
      StreamController<LiveMessage>.broadcast();
  final StreamController<Set<String>> _presence =
      StreamController<Set<String>>.broadcast();
  RealtimeChannel? _channel;

  /// Presence messages received (sync rule 6: they count toward the bill too).
  int presenceEvents = 0;
  Set<String> _people = <String>{};
  int _otherDevices = 0;

  @override
  bool get othersHere => _otherDevices > 0;

  @override
  Set<String> get peopleHere => Set<String>.unmodifiable(_people);

  @override
  Stream<Set<String>> get presence => _presence.stream;

  @override
  Stream<LiveMessage> get messages => _messages.stream;

  @override
  Future<void> join() {
    final joined = Completer<void>();
    final channel = client.channel(
      'board:$boardId',
      opts: RealtimeChannelConfig(key: deviceId, private: true),
    );
    for (final event in _events) {
      channel.onBroadcast(
        event: event,
        callback: (message) => _receive(event, message),
      );
    }
    channel
      ..onPresenceSync((_) => _recount(channel))
      ..onPresenceJoin((_) => _recount(channel))
      ..onPresenceLeave((_) => _recount(channel));
    channel.subscribe((status, error) async {
      if (status == RealtimeSubscribeStatus.subscribed) {
        await channel.track(<String, Object?>{'user': userId});
        if (!joined.isCompleted) joined.complete();
      } else if (status != RealtimeSubscribeStatus.closed &&
          !joined.isCompleted) {
        joined.completeError(StateError('live channel $status: $error'));
      }
    });
    _channel = channel;
    return joined.future.timeout(const Duration(seconds: 20));
  }

  @override
  Future<void> leave() async {
    final channel = _channel;
    _channel = null;
    if (channel != null) await client.removeChannel(channel);
    _otherDevices = 0;
    _people = <String>{};
  }

  @override
  void send(String event, Map<String, Object?> payload) {
    final channel = _channel;
    if (channel == null) return;
    unawaited(
      channel
          .sendBroadcastMessage(
            event: event,
            payload: <String, Object?>{'from': userId, 'd': payload},
          )
          .catchError((Object _) => ChannelResponse.error),
    );
  }

  /// Counts the other devices and the people behind them.
  void _recount(RealtimeChannel channel) {
    presenceEvents++;
    final others = channel.presenceState().where((s) => s.key != deviceId);
    _otherDevices = others.length;
    _people = <String>{
      for (final state in others)
        for (final p in state.presences)
          if (p.payload['user'] is String) p.payload['user']! as String,
    };
    _presence.add(peopleHere);
  }

  /// Unwraps one broadcast. The client gives our {from, d} at the top level (seen with
  /// realtime_client 2.13); older clients nested it under "payload", so both are read.
  void _receive(String event, Map<String, dynamic> message) {
    final parsed = parseBroadcast(event, message);
    if (parsed != null) _messages.add(parsed);
  }

  /// Reads one broadcast message, or null when it is not ours.
  static LiveMessage? parseBroadcast(
    String event,
    Map<String, dynamic> message,
  ) {
    final inner = message['payload'] is Map
        ? message['payload'] as Map
        : message;
    final from = inner['from'];
    final data = inner['d'];
    if (from is! String || data is! Map) return null;
    return LiveMessage(event, from, Map<String, Object?>.from(data));
  }
}
