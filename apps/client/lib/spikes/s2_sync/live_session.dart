// Spike S2: turns local drawing into batched live messages, and remote messages into lines.
// Owns batching (5 per second), the "only when someone else is here" rule, counters and round-trip times.
// Used by s2_main.dart. Throwaway code for Phase 1 only.

import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'live_transport.dart';

/// A batch of points from another device, already scaled to 0..1 of the board.
class RemoteBatch {
  const RemoteBatch({
    required this.strokeId,
    required this.points,
    required this.ended,
  });

  final int strokeId;
  final List<Offset> points;
  final bool ended;
}

/// Sends local points in batches and answers remote batches with an ack,
/// so the sender can time the round trip.
class LiveSession {
  LiveSession({
    required this.transport,
    required this.deviceId,
    this.batchInterval = const Duration(milliseconds: 200),
  });

  final LiveTransport transport;
  final String deviceId;
  final Duration batchInterval;

  /// Called for every batch from another device.
  void Function(RemoteBatch batch)? onRemoteBatch;

  final Stopwatch _clock = Stopwatch()..start();
  final List<int> _pending = <int>[];
  final Map<int, int> _sentAtMicros = <int, int>{};
  StreamSubscription<LiveEvent>? _subscription;
  Timer? _timer;
  int _nextBatchId = 0;
  int _strokeId = 0;
  bool _strokeEnded = false;

  // Counters, reset by resetCounters().
  int batchesSent = 0;
  int batchesSuppressed = 0;
  int batchesReceived = 0;
  int acksSent = 0;
  int pointsSent = 0;
  int bytesSent = 0;
  final List<double> roundTripsMs = <double>[];

  /// Starts listening and the batch timer.
  void start() {
    _subscription = transport.events.listen(_onEvent);
    _timer = Timer.periodic(batchInterval, (_) => _flush());
  }

  /// Stops the timer and listening.
  Future<void> stop() async {
    _timer?.cancel();
    await _subscription?.cancel();
  }

  /// Sets all counters to zero, between measurement phases.
  void resetCounters() {
    batchesSent = 0;
    batchesSuppressed = 0;
    batchesReceived = 0;
    acksSent = 0;
    pointsSent = 0;
    bytesSent = 0;
    roundTripsMs.clear();
    _sentAtMicros.clear();
  }

  /// A local line starts at [point], given as 0..1 of the board.
  void localDown(Offset point) {
    _flush(); // Send what is left of the previous line first.
    _strokeId++;
    _strokeEnded = false;
    _add(point);
  }

  /// The local line moves to [point] (0..1 of the board).
  void localMove(Offset point) => _add(point);

  /// The local line ends.
  void localUp() => _strokeEnded = true;

  /// Adds one local point, scaled to the shared 0..10000 grid, to the next batch.
  void _add(Offset point) {
    // 0..10000 integers keep the message small and are precise to 0.01%.
    _pending
      ..add((point.dx * 10000).round())
      ..add((point.dy * 10000).round());
  }

  /// Sends the points gathered since the last batch, but only when another
  /// device is on the board (COST-1). Alone, the points are simply dropped.
  void _flush() {
    if (_pending.isEmpty && !_strokeEnded) return;
    if (transport.peers.value == 0) {
      batchesSuppressed++;
    } else {
      final id = _nextBatchId++;
      final payload = <String, dynamic>{
        'id': id,
        'from': deviceId,
        's': _strokeId,
        'p': List<int>.of(_pending),
        'e': _strokeEnded,
      };
      _sentAtMicros[id] = _clock.elapsedMicroseconds;
      transport.send('batch', payload);
      batchesSent++;
      pointsSent += _pending.length ~/ 2;
      bytesSent += utf8.encode(jsonEncode(payload)).length;
    }
    _pending.clear();
    if (_strokeEnded) _strokeEnded = false;
  }

  /// Handles one message from the channel: a peer's batch (answered with an ack) or an ack for us.
  void _onEvent(LiveEvent event) {
    final data = event.payload;
    if (event.event == 'batch' && data['from'] != deviceId) {
      batchesReceived++;
      // Answer first, draw second, so the round trip is not slowed by drawing.
      transport.send('ack', <String, dynamic>{
        'id': data['id'],
        'to': data['from'],
      });
      acksSent++;
      onRemoteBatch?.call(_decode(data));
    } else if (event.event == 'ack' && data['to'] == deviceId) {
      final sentAt = _sentAtMicros.remove(data['id']);
      if (sentAt != null) {
        roundTripsMs.add((_clock.elapsedMicroseconds - sentAt) / 1000);
      }
    }
  }

  /// Turns a received batch message back into points and stroke ends.
  RemoteBatch _decode(Map<String, dynamic> data) {
    final raw = (data['p'] as List).cast<num>();
    return RemoteBatch(
      strokeId: data['s'] as int,
      ended: data['e'] as bool,
      points: <Offset>[
        for (var i = 0; i + 1 < raw.length; i += 2)
          Offset(raw[i] / 10000, raw[i + 1] / 10000),
      ],
    );
  }
}
