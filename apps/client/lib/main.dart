// Entry point of the Loud Lines app: error reports, the server connection, then the app shell.
// Owns startup only; the shell and screens live in app.dart and lib/screens.
// Used by the Flutter runner on every platform.

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'account/backend.dart';
import 'app.dart';
import 'l10n/strings.dart';
import 'platform/error_reports.dart';

/// Starts the app. For screenshots, pick the demo state and language with
/// --dart-define=LL_START=invite and LL_LANG=he, or on Windows with the
/// program arguments --start=invite --lang=he.
/// With --dart-define=LL_SUPABASE_URL=... and LL_SUPABASE_KEY=... the app signs in to that server;
/// without them it is the Phase 2 demo with fake data.
Future<void> main(List<String> args) => runWithErrorReports(() => _start(args));

/// Connects to the server (if set) and runs the app.
Future<void> _start(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  _registerFontLicenses();
  final accounts = await connectBackend(BackendSettings.fromEnvironment());
  final start = _arg(args, 'start') ?? const String.fromEnvironment('LL_START');
  final lang = _arg(args, 'lang') ?? const String.fromEnvironment('LL_LANG');
  runApp(
    LoudLinesApp(
      start: DemoStart.values.firstWhere(
        (s) => s.name == start,
        orElse: () => DemoStart.boardWithFriend,
      ),
      language: switch (lang) {
        'he' => AppLanguage.he,
        'en' => AppLanguage.en,
        _ => null,
      },
      accounts: accounts,
      // The pane bar only in the real Windows app, never in tests or the S4 spike entry.
      windowsPane: defaultTargetPlatform == TargetPlatform.windows && !kIsWeb,
    ),
  );
}

/// Adds the OFL texts of the bundled fonts to the app's license list, as the OFL asks.
void _registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final font in <String>['Karantina', 'Rubik']) {
      final text = await rootBundle.loadString('assets/fonts/OFL-$font.txt');
      yield LicenseEntryWithLineBreaks(<String>[font], text);
    }
  });
}

/// The value of a "--name=value" program argument, or null.
String? _arg(List<String> args, String name) {
  for (final a in args) {
    if (a.startsWith('--$name=')) return a.substring(name.length + 3);
  }
  return null;
}
