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
      await server.setWidgetBoards(id, await host.widgetBoards());
      return id;
    } on Object catch (e) {
      debugPrint('device registration failed: $e');
      return null;
    }
  }
}
