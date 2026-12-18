// Entry point of the Loud Lines app: reads the demo start options and runs the app shell.
// Owns startup only; the shell and screens live in app.dart and lib/screens.
// Used by the Flutter runner on every platform.

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'app.dart';
import 'l10n/strings.dart';

/// Starts the app. For screenshots, pick the demo state and language with
/// --dart-define=LL_START=invite and LL_LANG=he, or on Windows with the
/// program arguments --start=invite --lang=he.
void main(List<String> args) {
  _registerFontLicenses();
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
