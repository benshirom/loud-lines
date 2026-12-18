// How the app hands text to other apps: the system share sheet on phones, the clipboard elsewhere.
// Owns the one choice between sharing and copying; screens get a ShareText they can replace in tests.
// Used by the invite screen.

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

/// Hands text to other apps. Returns true when it was shared, false when it was copied instead.
typedef ShareText = Future<bool> Function(String text, {String? subject});

/// Shares [text] with the system on Android and iOS; copies it to the clipboard everywhere else.
Future<bool> shareTextWithSystem(String text, {String? subject}) async {
  final isPhone =
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;
  if (isPhone) {
    try {
      await SharePlus.instance.share(ShareParams(text: text, subject: subject));
      return true;
    } catch (_) {
      // The share sheet failed: the clipboard still works.
    }
  }
  await Clipboard.setData(ClipboardData(text: text));
  return false;
}
