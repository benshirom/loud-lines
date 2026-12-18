// Spike S2: LiveTransport on Supabase Realtime (Broadcast for points, Presence for "who is here").
// Owns the Supabase client and the one channel. Public channel for the spike only:
// the real app uses private channels authorized per board member (sync rule 9, Phase 3).

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase/supabase.dart';

import 'live_transport.dart';

/// Supabase Realtime implementation of [LiveTransport].
class SupabaseLiveTransport implements LiveTransport {
  SupabaseLiveTransport({
    required String url,
    required String publishableKey,
    required this.channelName,
    required this.deviceId,
  }) : _client = SupabaseClient(url, publishableKey);

  final String channelName;
  final String deviceId;
  final SupabaseClient _client;
  final StreamController<LiveEvent> _events =
      StreamController<LiveEvent>.broadcast();
  final ValueNotifier<int> _peers = ValueNotifier<int>(0);
  RealtimeChannel? _channel;
  int _presenceEvents = 0;

  /// Broadcast event names this spike listens to.
  static const List<String> eventNames = <String>['batch', 'ack'];

  @override
  Stream<LiveEvent> get events => _events.stream;

  @override
  ValueListenable<int> get peers => _peers;

  @override
  int get presenceEventsReceived => _presenceEvents;

  @override
  Future<void> connect() {
    final joined = Completer<void>();
    // The presence key is our device id, so we can tell ourselves apart.
    final channel = _client.channel(
      channelName,
      opts: RealtimeChannelConfig(key: deviceId),
    );
    for (final name in eventNames) {
      channel.onBroadcast(
        event: name,
        callback: (message) => _events.add(LiveEvent(name, _inner(message))),
      );
    }
    channel
      ..onPresenceSync((_) => _onPresence(channel))
      ..onPresenceJoin((_) => _onPresence(channel))
      ..onPresenceLeave((_) => _onPresence(channel));
    channel.subscribe((status, error) async {
      if (status == RealtimeSubscribeStatus.subscribed) {
        await channel.track(<String, dynamic>{'device': deviceId});
        if (!joined.isCompleted) joined.complete();
      } else if (status != RealtimeSubscribeStatus.closed &&
          !joined.isCompleted) {
        joined.completeError('Realtime $status: $error');
      }
    });
    _channel = channel;
    return joined.future.timeout(const Duration(seconds: 20));
  }

  @override
  Future<void> close() async {
    final channel = _channel;
    if (channel != null) await _client.removeChannel(channel);
    await _client.dispose();
  }

  @override
  void send(String event, Map<String, dynamic> payload) {
    // Fire and forget: live points are allowed to be lost (the database is the truth).
    unawaited(_channel?.sendBroadcastMessage(event: event, payload: payload));
  }

  /// Counts a presence message and recounts the other devices.
  void _onPresence(RealtimeChannel channel) {
    _presenceEvents++;
    _peers.value = channel
        .presenceState()
        .where((state) => state.key != deviceId)
        .length;
  }

  /// The broadcast callback gets the whole message; our data is in 'payload'.
  Map<String, dynamic> _inner(Map<String, dynamic> message) {
    final inner = message['payload'];
    return inner is Map ? Map<String, dynamic>.from(inner) : message;
  }
}
