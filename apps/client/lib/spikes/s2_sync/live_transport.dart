// Spike S2: the small interface every live transport must offer (plan section 5, sync rule 8).
// Owns only the contract: join a board channel, see who else is there, send and receive events.
// Used by live_session.dart; implemented by supabase_live_transport.dart. Throwaway code for Phase 1.

import 'package:flutter/foundation.dart';

/// One event received from another device.
class LiveEvent {
  const LiveEvent(this.event, this.payload);

  final String event;
  final Map<String, dynamic> payload;
}

/// A live channel for one board. Can be replaced if cost or limits demand it.
abstract class LiveTransport {
  /// Joins the channel and announces this device as present.
  Future<void> connect();

  /// Leaves the channel.
  Future<void> close();

  /// Sends one event to everyone else on the channel.
  void send(String event, Map<String, dynamic> payload);

  /// Events sent by other devices.
  Stream<LiveEvent> get events;

  /// How many other devices are on the channel right now.
  ValueListenable<int> get peers;

  /// Presence messages this device received (they count toward the bill too).
  int get presenceEventsReceived;
}
