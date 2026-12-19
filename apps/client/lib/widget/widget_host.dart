// Talks to the native home screen widget on this device through the "loudlines/widget" channel.
// Owns the Dart side of that channel: show my own new image at once, read the push token and the
// boards my widgets show. Used by widget_publisher.dart and device_registration.dart (decision 0015).

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// What the app needs from the native widget side. A fake in tests; nothing on Windows.
abstract class WidgetHost {
  /// Shows my own new image of [boardId] on this device's widgets for that board, with no push.
  Future<void> showImage(
    String boardId,
    int pageNumber,
    int pageSeq,
    Uint8List png,
  );

  /// This device's push token, or null when push is not available (no Firebase, Windows, iOS for now).
  Future<String?> pushToken();

  /// The boards the widgets on this device are set to.
  Future<List<String>> widgetBoards();

  /// Tells the widgets my boards (id and name); a widget of a board not in the list shows "no access".
  Future<void> setBoards(List<(String, String)> boards);

  /// The server address, so the push service accepts image URLs only from it.
  Future<void> setServer(String url);

  /// Sign-out: the widgets forget boards, names and images.
  Future<void> clearAll();

  /// The board a widget tap asked to open when the app started from it, once; then null.
  Future<String?> takeOpenRequest();

  /// Called when a widget is tapped while the app is open.
  set onOpenBoard(void Function(String boardId)? handler);
}

/// The real channel. Every call is a no-op where the platform has no widget (MissingPluginException).
class ChannelWidgetHost implements WidgetHost {
  const ChannelWidgetHost();

  static const MethodChannel _channel = MethodChannel('loudlines/widget');

  /// Shows [png] on my own widgets for [boardId] (Android keeps it only if it is newer).
  @override
  Future<void> showImage(
    String boardId,
    int pageNumber,
    int pageSeq,
    Uint8List png,
  ) async {
    await _call<void>('showImage', <String, Object>{
      'board': boardId,
      'number': pageNumber,
      'seq': pageSeq,
      'png': png,
    });
  }

  /// The FCM token from the native side.
  @override
  Future<String?> pushToken() => _call<String>('pushToken');

  /// The board ids of this device's widgets.
  @override
  Future<List<String>> widgetBoards() async =>
      (await _call<List<Object?>>('widgetBoards'))
          ?.whereType<String>()
          .toList() ??
      <String>[];

  @override
  Future<void> setBoards(List<(String, String)> boards) async {
    await _call<void>('setBoards', <String, Object>{
      'boards': <Map<String, String>>[
        for (final (id, name) in boards)
          <String, String>{'id': id, 'name': name},
      ],
    });
  }

  @override
  Future<void> setServer(String url) async =>
      _call<void>('setServer', <String, Object>{'url': url});

  @override
  Future<void> clearAll() async => _call<void>('clearAll');

  @override
  Future<String?> takeOpenRequest() => _call<String>('takeOpenRequest');

  @override
  set onOpenBoard(void Function(String boardId)? handler) {
    _channel.setMethodCallHandler(
      handler == null
          ? null
          : (call) async {
              final board = call.arguments;
              if (call.method == 'openBoard' && board is String) handler(board);
            },
    );
  }

  /// Calls [method]; returns null where the channel does not exist or fails.
  Future<T?> _call<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      debugPrint('widget channel $method failed: ${e.code} ${e.message}');
      return null;
    }
  }
}
