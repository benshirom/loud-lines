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
