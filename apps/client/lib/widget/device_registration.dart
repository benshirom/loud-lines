// Registers this phone for widget pushes and tells the server which boards its widgets show (decision 0015).
// Owns the device id of the signed-in user on this device for the current app run.
// Used by app.dart after sign-in and when the widgets change; does nothing without a push token.

import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

import 'widget_host.dart';
import 'widget_server.dart';

/// Keeps this device's push registration and widget boards up to date on the server.
class DeviceRegistration {
  DeviceRegistration({
    required this.server,
    required this.host,
    String? platform,
  }) : platform = platform ?? (Platform.isIOS ? 'ios' : 'android');

  final WidgetServer server;
  final WidgetHost host;

  /// "android" or "ios".
  final String platform;

  /// This device's row id after a successful [sync], or null.
  String? deviceId;

  /// Registers the push token (if any) and sends the widget boards. Returns the device id or null.
  /// Never throws: widgets are a convenience and must not break sign-in.
  Future<String?> sync() async {
    try {
      final token = await host.pushToken();
      if (token == null || token.isEmpty) return null;
      final id = await server.registerDevice(token, platform);
      deviceId = id;
      final boards = await host.widgetBoards();
      await server.setWidgetBoards(id, boards);
      await _refreshImages(boards);
      return id;
    } on Object catch (e) {
      debugPrint('device registration failed: $e');
      return null;
    }
  }

  /// Sign-out: removes this device on the server while my session still works. Never throws.
  Future<void> unregister() async {
    final id = deviceId;
    if (id == null) return;
    try {
      await server.unregisterDevice(id);
      deviceId = null;
    } on Object catch (e) {
      debugPrint('device unregister failed: $e');
    }
  }

  /// Gives each widget board its newest stored image (a new widget, or pushes missed while asleep).
  /// The native side keeps it only if it is newer than what it shows (widget rule 2).
  Future<void> _refreshImages(List<String> boards) async {
    for (final board in boards) {
      try {
        final image = await server.newestImage(board);
        if (image != null) {
          await host.showImage(board, image.number, image.seq, image.png);
        }
      } on Object catch (e) {
        debugPrint('widget image refresh failed for $board: $e');
      }
    }
  }
}
