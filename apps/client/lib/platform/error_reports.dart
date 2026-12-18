// Error tracking that never sends drawing content or personal text (docs/PLAN.md section 11, Phase 3).
// Owns the Sentry setup and scrubEvent, which strips every free-text field before a report leaves.
// Used by main.dart. Off unless the app is built with --dart-define=LL_SENTRY_DSN=...

import 'dart:async';

import 'package:sentry_flutter/sentry_flutter.dart';

/// The project address for error reports, or empty (then nothing is ever sent).
const String sentryDsn = String.fromEnvironment('LL_SENTRY_DSN');

/// Runs the app with error tracking when a DSN is set, otherwise just runs it.
Future<void> runWithErrorReports(FutureOr<void> Function() appRunner) async {
  if (sentryDsn.isEmpty) {
    await appRunner();
    return;
  }
  await SentryFlutter.init((options) {
    options.dsn = sentryDsn;
    options.sendDefaultPii = false;
    options.attachScreenshot = false;
    options.attachViewHierarchy = false;
    options.maxBreadcrumbs = 0;
    options.enableAutoNativeBreadcrumbs = false;
    options.tracesSampleRate = 0;
    options.beforeSend = (event, hint) => scrubEvent(event);
  }, appRunner: appRunner);
}

/// Keeps only what finds a bug: error type, stack, app and device versions.
/// Removes messages, error texts, breadcrumbs, user, request, tags and extra data,
/// because any of them could hold a name, an email, board text or line points.
SentryEvent scrubEvent(SentryEvent event) {
  event.message = null;
  event.breadcrumbs = null;
  event.user = null;
  event.request = null;
  event.tags = null;
  // Deprecated in Sentry but still sent when set, so it must still be cleared.
  // ignore: deprecated_member_use
  event.extra = null;
  event.serverName = null;
  event.transaction = null;
  event.culprit = null;
  for (final exception in event.exceptions ?? <SentryException>[]) {
    exception.value = null;
    exception.throwable = null;
    // Full file paths can hold the user's folder name (for example C:\Users\<name>).
    for (final frame in exception.stackTrace?.frames ?? <SentryStackFrame>[]) {
      frame.absPath = null;
    }
  }
  return event;
}
