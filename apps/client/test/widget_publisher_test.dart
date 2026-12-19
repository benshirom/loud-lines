// Unit tests of the widget publisher (Phase 5 step 4, decision 0015): an image only after a pause and only of
// stored operations, its name is the page number and page_seq, the throttle retry reports again, a clear gives
// the empty next page, and my own widget is shown at once. The image itself is checked by decoding the PNG.

import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:loudlines/sync/board_op.dart';
import 'package:loudlines/sync/sync_engine.dart';
import 'package:loudlines/widget/board_image.dart';
import 'package:loudlines/widget/device_registration.dart';
import 'package:loudlines/widget/widget_host.dart';
import 'package:loudlines/widget/widget_publisher.dart';
import 'package:loudlines/widget/widget_server.dart';

import 'support/fake_op_server.dart';

/// Records what the publisher sends; [answers] are given out in order (then "kept and pushed").
class FakeWidgetServer implements WidgetServer {
  final Map<String, Uint8List> files = <String, Uint8List>{};
  final List<String> reports = <String>[];
  final List<ImageAnswer> answers = <ImageAnswer>[];
  Map<String, int> numbers = <String, int>{};
  bool offline = false;

  /// When set, every report is refused with this server error (for example board_view_only).
  String? refuse;
  String? lastDevice;
  List<String>? widgetBoards;
  final Map<String, ({int number, int seq, Uint8List png})> stored =
      <String, ({int number, int seq, Uint8List png})>{};

  @override
  Future<int> pageNumber(String pageId) async =>
      numbers.putIfAbsent(pageId, () => numbers.length + 1);

  @override
  Future<void> upload(String path, Uint8List png) async {
    if (offline) throw const OfflineException();
    files[path] = png;
  }

  @override
  Future<ImageAnswer> report({
    required String boardId,
    required String pageId,
    required int pageSeq,
    required String path,
    String? deviceId,
  }) async {
    if (offline) throw const OfflineException();
    lastDevice = deviceId;
    reports.add(path);
    if (refuse != null) throw Exception(refuse);
    return answers.isEmpty
        ? const ImageAnswer(status: 'kept', pushed: true)
        : answers.removeAt(0);
  }

  @override
  Future<String> registerDevice(String token, String platform) async =>
      'device-$token';

  @override
  Future<({int number, int seq, Uint8List png})?> newestImage(
    String boardId,
  ) async => stored[boardId];

  final List<String> unregistered = <String>[];

  @override
  Future<void> unregisterDevice(String deviceId) async =>
      unregistered.add(deviceId);

  @override
  Future<void> setWidgetBoards(String deviceId, List<String> boardIds) async =>
      widgetBoards = boardIds;
}

/// Records images shown on my own widgets.
class FakeWidgetHost implements WidgetHost {
  final List<String> shown = <String>[];
  String? token = 'tok';

  @override
  Future<void> showImage(
    String boardId,
    int pageNumber,
    int pageSeq,
    Uint8List png,
  ) async => shown.add('$boardId/$pageNumber-$pageSeq');

  @override
  Future<String?> pushToken() async => token;

  @override
  Future<List<String>> widgetBoards() async => <String>['board'];

  @override
  Future<void> setBoards(List<(String, String)> boards) async {}

  @override
  Future<void> setServer(String url) async {}

  @override
  Future<void> clearAll() async {}

  @override
  Future<String?> takeOpenRequest() async => null;

  @override
  set onOpenBoard(void Function(String boardId)? handler) {}
}

final List<OpPoint> _points = <OpPoint>[
  for (var i = 0; i < 20; i++) OpPoint(0.1 + i * 0.04, 0.5, i * 16),
];

BoardOp _line(SyncEngine e) =>
    e.newStroke(style: 'brush', color: 0xFF000000, points: _points);

/// Counts pixels that are not paper in a PNG (the line is black, the paper is light).
Future<int> _inkPixels(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  final frame = await codec.getNextFrame();
  final data = (await frame.image.toByteData())!;
  var ink = 0;
  for (var i = 0; i < data.lengthInBytes; i += 4) {
    if (data.getUint8(i) < 100 &&
        data.getUint8(i + 1) < 100 &&
        data.getUint8(i + 2) < 100) {
      ink++;
    }
  }
  expect(frame.image.width, 500);
  expect(frame.image.height, 800);
  frame.image.dispose();
  return ink;
}

void main() {
  late FakeServer ops;
  late FakeLink link;
  late SyncEngine engine;
  late FakeWidgetServer server;
  late FakeWidgetHost host;

  setUp(() async {
    ops = FakeServer('board');
    link = FakeLink(ops);
    engine = SyncEngine(
      boardId: 'board',
      me: 'ada',
      server: link,
      store: MemoryOutbox(),
    );
    await engine.open();
    server = FakeWidgetServer();
    host = FakeWidgetHost();
  });

  WidgetPublisher publisher({
    Duration pause = const Duration(milliseconds: 50),
  }) => WidgetPublisher(
    engine: engine,
    server: server,
    host: host,
    deviceId: () => 'my-phone',
    pause: pause,
    paintDelay: const Duration(milliseconds: 20),
    errorWait: const Duration(milliseconds: 50),
  )..start();

  testWidgets('one image after the pause, named by page number and page_seq', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final p = publisher();
      await engine.add(_line(engine));
      await engine.add(_line(engine));
      expect(p.dirty, isTrue);
      expect(server.reports, isEmpty, reason: 'nothing before the pause');
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(server.reports, <String>['board/widget/1-2.png']);
      expect(server.lastDevice, 'my-phone');
      expect(host.shown, <String>[
        'board/1-2',
      ], reason: 'my own widget gets it at once');
      expect(
        await _inkPixels(server.files['board/widget/1-2.png']!),
        greaterThan(50),
      );
      expect(p.dirty, isFalse);
      p.dispose();
    });
  });

  testWidgets('a new change during the pause starts the pause again', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final p = publisher(pause: const Duration(milliseconds: 200));
      await engine.add(_line(engine));
      await Future<void>.delayed(const Duration(milliseconds: 120));
      await engine.add(_line(engine));
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(
        server.reports,
        isEmpty,
        reason: 'the second line moved the pause',
      );
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(server.reports, <String>['board/widget/1-2.png']);
      p.dispose();
    });
  });

  testWidgets(
    'unsent lines wait: the image stands only for stored operations',
    (tester) async {
      await tester.runAsync(() async {
        final p = publisher();
        link.online = false;
        await engine.add(_line(engine));
        expect(await p.publishNow(), isFalse);
        expect(server.reports, isEmpty);
        link.online = true;
        await engine.resume();
        expect(await p.publishNow(), isTrue);
        expect(server.reports, <String>['board/widget/1-1.png']);
        p.dispose();
      });
    },
  );

  testWidgets(
    'the throttle answer makes it report the same image again after retry_after',
    (tester) async {
      await tester.runAsync(() async {
        final p = publisher();
        server.answers.add(
          const ImageAnswer(status: 'kept', pushed: false, retryAfter: 1),
        );
        await engine.add(_line(engine));
        expect(await p.publishNow(), isFalse);
        expect(p.dirty, isTrue);
        await Future<void>.delayed(const Duration(milliseconds: 1500));
        expect(server.reports, <String>[
          'board/widget/1-1.png',
          'board/widget/1-1.png',
        ]);
        expect(p.dirty, isFalse);
        p.dispose();
      });
    },
  );

  testWidgets(
    'a pushed image is not sent twice; going to the background publishes at once',
    (tester) async {
      await tester.runAsync(() async {
        final p = publisher(pause: const Duration(hours: 1));
        await engine.add(_line(engine));
        await p.flush();
        expect(server.reports, <String>['board/widget/1-1.png']);
        await p.flush();
        expect(await p.publishNow(), isTrue);
        expect(
          server.reports,
          hasLength(1),
          reason: 'same page and seq: nothing new to send',
        );
        p.dispose();
      });
    },
  );

  testWidgets('after a clear the image is the empty next page', (tester) async {
    await tester.runAsync(() async {
      final p = publisher(pause: const Duration(hours: 1));
      await engine.add(_line(engine));
      await p.flush();
      await engine.clear();
      expect(p.dirty, isTrue, reason: 'a clear is my change too');
      await p.flush();
      expect(server.reports.last, 'board/widget/2-0.png');
      expect(await _inkPixels(server.files['board/widget/2-0.png']!), 0);
      p.dispose();
    });
  });

  testWidgets('a failed upload is tried again later', (tester) async {
    await tester.runAsync(() async {
      final p = publisher();
      server.offline = true;
      await engine.add(_line(engine));
      expect(await p.publishNow(), isFalse);
      server.offline = false;
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(server.reports, <String>['board/widget/1-1.png']);
      p.dispose();
    });
  });

  testWidgets(
    'in the background it sends the image painted in front and paints nothing',
    (tester) async {
      await tester.runAsync(() async {
        var paintsInBackground = 0;
        var inFront = true;
        final p = WidgetPublisher(
          engine: engine,
          server: server,
          host: host,
          pause: const Duration(hours: 1),
          paintDelay: const Duration(milliseconds: 20),
          painter: (items, {photos = const {}}) async {
            if (!inFront) paintsInBackground++;
            return paintBoardPng(items, photos: photos);
          },
        )..start();
        await engine.add(_line(engine));
        await Future<void>.delayed(const Duration(milliseconds: 300));
        expect(host.shown, <String>[
          'board/1-1',
        ], reason: 'painted in front after the short delay');
        await engine.add(
          _line(engine),
        ); // drawn, then Home at once: seq 2 was never painted
        inFront = false;
        p.setInFront(false);
        await p.flush();
        expect(
          paintsInBackground,
          0,
          reason: 'Android does not finish painting in the background',
        );
        expect(server.reports, <String>[
          'board/widget/1-1.png',
        ], reason: 'the newest painted image goes out');
        expect(p.dirty, isTrue, reason: 'seq 2 still has to reach the widgets');
        inFront = true;
        p.setInFront(true);
        await p.publishNow();
        expect(
          server.reports.last,
          'board/widget/1-2.png',
          reason: 'back in front, the rest is sent',
        );
        expect(p.dirty, isFalse);
        p.dispose();
      });
    },
  );

  testWidgets(
    'a painting that never finishes is given up and does not block the next one',
    (tester) async {
      await tester.runAsync(() async {
        var calls = 0;
        final p = WidgetPublisher(
          engine: engine,
          server: server,
          host: host,
          pause: const Duration(hours: 1),
          paintDelay: const Duration(hours: 1),
          paintTimeout: const Duration(milliseconds: 100),
          errorWait: const Duration(hours: 1),
          painter: (items, {photos = const {}}) {
            calls++;
            return calls == 1
                ? Completer<Uint8List>().future
                : paintBoardPng(items, photos: photos);
          },
        )..start();
        await engine.add(_line(engine));
        expect(
          await p.publishNow(),
          isFalse,
          reason: 'the stuck painting timed out',
        );
        expect(
          await p.publishNow(),
          isTrue,
          reason: 'the next try is not blocked',
        );
        expect(server.reports, <String>['board/widget/1-1.png']);
        p.dispose();
      });
    },
  );

  testWidgets('a refusal that never changes is not retried', (tester) async {
    await tester.runAsync(() async {
      final p = WidgetPublisher(
        engine: engine,
        server: server..refuse = 'board_view_only',
        host: host,
        pause: const Duration(hours: 1),
        paintDelay: const Duration(milliseconds: 20),
        errorWait: const Duration(milliseconds: 50),
      )..start();
      await engine.add(_line(engine));
      expect(await p.publishNow(), isFalse);
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(
        server.reports.length,
        1,
        reason: 'no retry every minute for a board that will not take images',
      );
      server.refuse = null;
      server.offline = true;
      await engine.add(_line(engine));
      await p.publishNow();
      server.offline = false;
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(
        server.reports.length,
        greaterThan(1),
        reason: 'an offline error is still retried',
      );
      p.dispose();
    });
  });

  test('sign-out removes this device on the server once', () async {
    final registration = DeviceRegistration(
      server: server,
      host: host,
      platform: 'android',
    );
    await registration.unregister();
    expect(server.unregistered, isEmpty, reason: 'nothing registered yet');
    registration.deviceId = 'device-1';
    await registration.unregister();
    await registration.unregister();
    expect(server.unregistered, <String>['device-1']);
  });

  testWidgets('an empty page paints only paper', (tester) async {
    await tester.runAsync(() async {
      final empty = await paintBoardPng(const []);
      expect(await _inkPixels(empty), 0);
    });
  });

  test('device registration sends the token and the widget boards; no token, no call', () async {
    final reg = DeviceRegistration(
      server: server,
      host: host,
      platform: 'android',
    );
    expect(await reg.sync(), 'device-tok');
    expect(server.widgetBoards, <String>['board']);
    expect(host.shown, isEmpty, reason: 'no stored image yet');
    server.stored['board'] = (
      number: 2,
      seq: 7,
      png: Uint8List.fromList(<int>[1]),
    );
    await reg.sync();
    expect(host.shown, <String>[
      'board/2-7',
    ], reason: 'a widget board gets its newest stored image');
    host.token = null;
    server.widgetBoards = null;
    final none = DeviceRegistration(
      server: server,
      host: host,
      platform: 'android',
    );
    expect(await none.sync(), isNull);
    expect(server.widgetBoards, isNull);
  });
}
