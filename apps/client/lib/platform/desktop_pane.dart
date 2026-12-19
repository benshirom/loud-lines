// The Dart side of the Windows desktop pane channel "loudlines/pane" (Phase 5 step 7, decision 0006).
// Owns the calls the pane bar makes (move, mode, hide), the arguments of a second app start and mode
// changes made from the tray menu (step 8).
// Used by screens/pane_bar.dart and app.dart; does nothing where the channel does not exist.

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Where the pane lives: on the desktop (under other windows), pinned on top, or a normal window.
enum PaneMode { desktop, pinned, normal }

/// Talks to the native pane.
class DesktopPaneControl {
  const DesktopPaneControl();

  static const MethodChannel _channel = MethodChannel('loudlines/pane');

  /// Starts moving the window with the mouse; call it from a press on the drag strip.
  Future<void> startDrag() => _call<void>('startDrag');

  /// The current mode, or desktop when the native side does not answer.
  Future<PaneMode> mode() async {
    final name = await _call<String>('mode');
    return PaneMode.values.firstWhere(
      (m) => m.name == name,
      orElse: () => PaneMode.desktop,
    );
  }

  /// Switches the mode; the native side saves it for the next start.
  Future<void> setMode(PaneMode mode) => _call<void>('setMode', mode.name);

  /// Hides the pane; it stays in the tray, where the menu also has Quit.
  Future<void> hide() => _call<void>('hide');

  /// Ends the app.
  Future<void> quit() => _call<void>('quit');

  static void Function(String commandLine)? _onArgs;
  static void Function(PaneMode mode)? _onModeChanged;

  /// Called with the command line of a second start of the app (single instance).
  set onArgs(void Function(String commandLine)? handler) {
    _onArgs = handler;
    _listen();
  }

  /// Called when the mode was changed from the tray menu.
  set onModeChanged(void Function(PaneMode mode)? handler) {
    _onModeChanged = handler;
    _listen();
  }

  static void _listen() {
    _channel.setMethodCallHandler((call) async {
      final args = call.arguments;
      if (call.method == 'args' && args is String) _onArgs?.call(args);
      if (call.method == 'modeChanged' && args is String) {
        for (final mode in PaneMode.values) {
          if (mode.name == args) _onModeChanged?.call(mode);
        }
      }
    });
  }

  Future<T?> _call<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      debugPrint('pane channel $method failed: ${e.code} ${e.message}');
      return null;
    }
  }
}
