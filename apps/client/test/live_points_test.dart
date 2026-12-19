// Tests of live point batching (COST-1, COST-2, decision 0004) and of friends' arriving lines.
// Pure logic with a fake 200 ms tick; the real channel is measured by evals/sync1.mjs.

import 'package:flutter_test/flutter_test.dart';
import 'package:loudlines/sync/live_channel.dart';
import 'package:loudlines/sync/live_points.dart';

/// Draws for [seconds] at 120 points per second, a new line every [lineMs] ms, ticking every 200 ms.
/// Returns the batches sent.
List<Map<String, Object?>> draw(
  LiveBatcher batcher, {
  required int seconds,
  required int lineMs,
  required bool othersHere,
}) {
  final sent = <Map<String, Object?>>[];
  var line = 0;
  for (var ms = 0; ms < seconds * 1000; ms += 8) {
    if (ms % lineMs == 0) {
      if (ms > 0) batcher.up();
      batcher.down('line-${line++}', 'brush', 0xFF000000, <num>[0.5, 0.5, 0]);
    } else {
      batcher.move(<num>[0.5, 0.5, ms % lineMs]);
    }
    if (ms % 200 == 0) {
      final batch = batcher.tick(othersHere: othersHere);
      if (batch != null) sent.add(batch);
    }
  }
  return sent;
}

void main() {
  test('COST-1: drawing alone sends 0 live point messages', () {
    final batcher = LiveBatcher();
    final sent = draw(batcher, seconds: 10, lineMs: 400, othersHere: false);
    expect(sent, isEmpty);
    expect(batcher.sent, 0);
    expect(batcher.dropped, greaterThan(0));
  });

  test('COST-2: at most 300 batches per drawing minute, even with very short lines', () {
    final batcher = LiveBatcher();
    // A new line every 104 ms (shorter than a batch): the spike sent extra batches here.
    final sent = draw(batcher, seconds: 60, lineMs: 104, othersHere: true);
    expect(sent.length, lessThanOrEqualTo(300));
    expect(sent.length, greaterThan(290));
  });

  test('one batch carries the end of one line and the start of the next', () {
    final batcher = LiveBatcher()
      ..down('a', 'brush', 1, <num>[0.1, 0.1, 0])
      ..move(<num>[0.2, 0.2, 8])
      ..up()
      ..down('b', 'marker', 2, <num>[0.3, 0.3, 0]);
    final batch = batcher.tick(othersHere: true)!;
    final lines = batch['l']! as List<Object?>;
    expect(lines, hasLength(2));
    expect((lines[0]! as Map)['e'], isTrue);
    expect((lines[1]! as Map)['st'], 'marker');
  });

  test(
    'a friend\'s line arrives in parts and goes away when its operation lands',
    () {
      final sender = LiveBatcher()..down('a', 'brush', 1, <num>[0.1, 0.1, 0]);
      final ink = LiveInk()..receive('bo', sender.tick(othersHere: true)!, 0);
      sender
        ..move(<num>[0.2, 0.2, 8])
        ..up();
      ink.receive('bo', sender.tick(othersHere: true)!, 200);
      final line = ink.lines.single;
      expect(line.points, hasLength(2));
      expect(line.style, 'brush');
      expect(line.ended, isTrue);
      ink.landed('a');
      expect(ink.lines, isEmpty);
    },
  );

  test('lines are kept per sender as the sender names itself', () {
    final ink = LiveInk()
      ..receive('ada', <String, Object?>{
        'l': <Object?>[
          <String, Object?>{
            'id': 'x',
            'p': <Object?>[
              <num>[0.1, 0.1, 0],
            ],
          },
        ],
      }, 0)
      ..receive('mallory', <String, Object?>{
        'l': <Object?>[
          <String, Object?>{
            'id': 'x',
            'p': <Object?>[
              <num>[0.9, 0.9, 0],
            ],
          },
        ],
      }, 10);
    // Broadcast has no server-checked sender: a member can name anyone, but cannot add to
    // another sender's line under that sender's name and the same id unless it names them.
    final ada = ink.lines.firstWhere((l) => l.from == 'ada');
    expect(ada.points, hasLength(1));
    expect(ink.lines, hasLength(2));
  });

  test('lines that stop arriving are dropped after a while', () {
    final ink = LiveInk(staleMs: 1000)
      ..receive('bo', <String, Object?>{
        'l': <Object?>[
          <String, Object?>{
            'id': 'x',
            'p': <Object?>[
              <num>[0.1, 0.1, 0],
            ],
          },
        ],
      }, 0)
      ..dropStale(500);
    expect(ink.lines, hasLength(1));
    ink.dropStale(1500);
    expect(ink.lines, isEmpty);
  });

  test(
    'a broadcast is read at the top level and when nested under payload',
    () {
      final data = <String, dynamic>{
        'from': 'bo',
        'd': <String, dynamic>{'page': 'p', 'seq': 3},
      };
      for (final message in <Map<String, dynamic>>[
        <String, dynamic>{...data, 'event': 'op', 'type': 'broadcast'},
        <String, dynamic>{'payload': data, 'event': 'op'},
      ]) {
        final parsed = SupabaseLiveLink.parseBroadcast('op', message)!;
        expect(parsed.from, 'bo');
        expect(parsed.payload['seq'], 3);
      }
      expect(
        SupabaseLiveLink.parseBroadcast('op', <String, dynamic>{'x': 1}),
        isNull,
      );
    },
  );

  group('reviewer, Phase 4', () {
    test(
      'a late batch for a line that already landed does not bring it back',
      () {
        final ink = LiveInk()..landed('x');
        ink.receive('bo', <String, Object?>{
          'l': <Object?>[
            <String, Object?>{
              'id': 'x',
              'p': <Object?>[
                <num>[0.1, 0.1, 0],
              ],
              'e': true,
            },
          ],
        }, 0);
        expect(ink.lines, isEmpty);
      },
    );

    test(
      'the "new operation" hint rides in the next batch: no extra message',
      () {
        final batcher = LiveBatcher()
          ..down('a', 'brush', 1, <num>[0.1, 0.1, 0])
          ..up()
          ..hint('page-1', 7);
        final batch = batcher.tick(othersHere: true)!;
        expect(batch['op'], <String, Object?>{'page': 'page-1', 'seq': 7});
        expect(batcher.sent, 1);
        expect(batcher.tick(othersHere: true), isNull);
      },
    );

    test('alone, a hint is not sent either', () {
      final batcher = LiveBatcher()..hint('page-1', 7);
      expect(batcher.tick(othersHere: false), isNull);
      expect(batcher.sent, 0);
    });

    for (final bad in <Object?>[
      <String, Object?>{'l': 'not a list'},
      <String, Object?>{
        'l': <Object?>[
          <String, Object?>{'id': 3, 'p': <Object?>[]},
        ],
      },
      <String, Object?>{
        'l': <Object?>[
          <String, Object?>{
            'id': 'x',
            'p': <Object?>[
              <num>[0.5],
            ],
          },
        ],
      },
      <String, Object?>{
        'l': <Object?>[
          <String, Object?>{
            'id': 'x',
            'p': <Object?>['a', 'b'],
          },
        ],
      },
      <String, Object?>{
        'l': <Object?>[
          <String, Object?>{
            'id': 'x',
            'p': List<Object?>.filled(5000, <num>[0.1, 0.1, 0]),
          },
        ],
      },
      <String, Object?>{
        'op': <String, Object?>{'page': 5, 'seq': 'x'},
      },
    ]) {
      test(
        'a broken batch is ignored whole: ${bad.toString().split(",").first}',
        () {
          expect(parseLiveBatch(bad), isNull);
          final ink = LiveInk()..receive('bo', bad, 0);
          expect(ink.lines, isEmpty);
        },
      );
    }
  });
}
