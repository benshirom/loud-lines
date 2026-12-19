// Eval SYNC-2: 10 simulated devices with random actions, lost requests and answers, going offline,
// app kills and clears end with identical boards: 100 runs of 100 actions (docs/PLAN.md section 7).
// Also checks that no line is lost or doubled (the SYNC-3 rule inside the simulation).
// Runs the real SyncEngine and reducer against test/support/fake_op_server.dart.

import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:loudlines/sync/board_op.dart';
import 'package:loudlines/sync/page_state.dart';
import 'package:loudlines/sync/sync_engine.dart';

import 'support/fake_op_server.dart';

const int devices = 10;
const int actionsPerRun = 100;
const int runs = 100;

/// One simulated run. Returns the problems found (empty means pass) and some counts.
Future<({List<String> problems, Map<String, int> counts})> simulate(
  int seed,
) async {
  final random = Random(seed);
  final server = FakeServer('board');
  final outboxes = List<MemoryOutbox>.generate(devices, (_) => MemoryOutbox());
  final links = List<FakeLink>.generate(
    devices,
    (i) => FakeLink(
      server,
      random: Random(seed * 131 + i),
      loseRequest: 0.1,
      loseAnswer: 0.1,
    ),
  );
  final hints = <({int to, String page, int seq})>[];
  final drawn = <String>[]; // author + payload of every line drawn, as JSON
  // Lines their own author later erased or undid. After a clear these may rightly never be stored:
  // a line I undid offline must not come back on the new page (reviewer, Phase 4).
  final retracted = <String>{};
  final counts = <String, int>{
    'draw': 0,
    'erase': 0,
    'undo': 0,
    'offline': 0,
    'kill': 0,
    'clear': 0,
    'hints': 0,
  };
  var restarts = 0;

  SyncEngine makeEngine(int i) {
    final engine = SyncEngine(
      boardId: 'board',
      me: 'user$i',
      server: links[i],
      store: outboxes[i],
      ids: IdMaker(Random(seed * 7919 + i * 31 + (restarts++) * 100003)),
      fetchLimit: 3, // tiny, so catch-up across several fetches is exercised (the server allows 1000)
      // Snapshots often, so opening from one, folding, and the undo limit are exercised (rule 10).
      snapshotEvery: 12,
      snapshotRetry: Duration.zero,
    );
    // Tell the others, as the live channel would; delivered later, and some hints get lost.
    engine.onStored = (page, seq) {
      for (var to = 0; to < devices; to++) {
        if (to != i) hints.add((to: to, page: page, seq: seq));
      }
    };
    return engine;
  }

  final engines = List<SyncEngine>.generate(devices, makeEngine);
  for (final e in engines) {
    await e.open();
  }

  for (var step = 0; step < actionsPerRun; step++) {
    final i = random.nextInt(devices);
    final e = engines[i];
    final roll = random.nextDouble();
    if (e.pageId == null) {
      await e.resume();
      continue;
    }
    if (roll < 0.40) {
      counts['draw'] = counts['draw']! + 1;
      final op = e.newStroke(
        style: <String>['brush', 'fineLiner', 'marker'][random.nextInt(3)],
        color: 0xFF000000 + random.nextInt(0xFFFFFF),
        points: <OpPoint>[
          for (var k = 0; k < 3 + random.nextInt(6); k++)
            OpPoint(random.nextDouble(), random.nextDouble() * 1.6, k * 16),
        ],
      );
      drawn.add(jsonEncode(<Object?>[op.authorId, op.payload]));
      await e.add(op);
    } else if (roll < 0.55) {
      final items = e.visible;
      if (items.isEmpty) continue;
      counts['erase'] = counts['erase']! + 1;
      final item = items[random.nextInt(items.length)];
      if (item.authorId == e.me) {
        retracted.add(jsonEncode(<Object?>[item.authorId, item.payload]));
      }
      final partly =
          item.kind == OpKind.stroke &&
          item.points.length >= 2 &&
          random.nextBool();
      await e.add(
        e.newErase(
          removed: <String>[item.id],
          pieces: partly
              ? <ErasePiece>[
                  ErasePiece(
                    id: e.ids.next(),
                    of: item.id,
                    points: item.points.sublist(0, item.points.length ~/ 2),
                  ),
                ]
              : const <ErasePiece>[],
        ),
      );
    } else if (roll < 0.67) {
      counts['undo'] = counts['undo']! + 1;
      final target = e.all.where((op) => op.id == e.undoTarget);
      if (target.isNotEmpty && target.single.kind == OpKind.stroke) {
        retracted.add(
          jsonEncode(<Object?>[target.single.authorId, target.single.payload]),
        );
      }
      await e.undo();
    } else if (roll < 0.75) {
      counts['offline'] = counts['offline']! + 1;
      links[i].online = !links[i].online;
      if (links[i].online) await e.resume();
    } else if (roll < 0.80) {
      counts['kill'] = counts['kill']! + 1;
      engines[i] = makeEngine(
        i,
      ); // the app was killed: only the outbox survives
      await engines[i].open();
    } else if (roll < 0.83) {
      counts['clear'] = counts['clear']! + 1;
      try {
        await e.clear();
      } on OfflineException {
        // No network: the clear is not queued, like a button that says "no connection".
      }
    } else {
      final due = List.of(hints);
      hints.clear();
      for (final h in due) {
        if (random.nextDouble() < 0.2) continue; // lost on the way
        counts['hints'] = counts['hints']! + 1;
        await engines[h.to].hint(h.page, h.seq);
      }
    }
  }

  // Everyone comes back with a good network and syncs (twice, so late senders reach everyone).
  for (final link in links) {
    link
      ..online = true
      ..loseRequest = 0
      ..loseAnswer = 0;
  }
  for (var round = 0; round < 2; round++) {
    for (final e in engines) {
      await e.resume();
    }
  }

  final problems = <String>[];
  String key(List<PageItem> items) => items
      .map(
        (it) =>
            '${it.id}@${it.rank}:${jsonEncode(it.points.map((p) => p.toJson()).toList())}',
      )
      .join('|');
  final truth = key(PageState.visible(server.opsByPage[server.livePage]!));
  for (var i = 0; i < devices; i++) {
    final e = engines[i];
    if (e.pending.isNotEmpty) {
      problems.add('device $i still has ${e.pending.length} unsent');
    }
    if (e.pageId != server.livePage) {
      problems.add('device $i is on ${e.pageId}, live is ${server.livePage}');
    }
    if (key(e.visible) != truth) {
      problems.add('device $i shows a different board');
    }
  }

  // Nothing doubled: no drawn line is stored twice. Nothing lost: every drawn line its author did not
  // take back is stored exactly once, on some page.
  final stored = <String, int>{};
  for (final op in server.allOps.where((op) => op.kind == OpKind.stroke)) {
    final k = jsonEncode(<Object?>[op.authorId, op.payload]);
    stored[k] = (stored[k] ?? 0) + 1;
  }
  for (final d in drawn) {
    final n = stored[d] ?? 0;
    if (n > 1 || (n == 0 && !retracted.contains(d))) {
      problems.add('a drawn line is stored $n times');
    }
  }
  counts['pages'] = server.pages.length;
  counts['ops'] = server.allOps.length;
  return (problems: problems, counts: counts);
}

void main() {
  test(
    'SYNC-2: $runs runs of $actionsPerRun actions on $devices devices end identical',
    () async {
      var failedRuns = 0;
      final totals = <String, int>{};
      for (var seed = 1; seed <= runs; seed++) {
        final result = await simulate(seed);
        result.counts.forEach((k, v) => totals[k] = (totals[k] ?? 0) + v);
        if (result.problems.isNotEmpty) {
          failedRuns++;
          if (failedRuns <= 3) {
            // ignore: avoid_print
            print('SYNC2 seed $seed: ${result.problems.take(5).join('; ')}');
          }
        }
      }
      // ignore: avoid_print
      print(
        'SYNC2 ${failedRuns == 0 ? 'PASS' : 'FAIL'}: ${runs - failedRuns}/$runs runs identical; totals $totals',
      );
      expect(failedRuns, 0);
    },
  );
}
