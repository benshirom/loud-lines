// Test setup run before every test file: loads the real app fonts.
// Owns font loading only, so layout checks measure Karantina and Rubik, not the test font.
// Used automatically by flutter test for every file under test/.

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// Loads the bundled fonts, then runs the tests.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  await _load('Karantina', <String>[
    'assets/fonts/Karantina-Regular.ttf',
    'assets/fonts/Karantina-Bold.ttf',
  ]);
  await _load('Rubik', <String>['assets/fonts/Rubik-wght.ttf']);
  await testMain();
}

/// Registers the font files under one family name.
Future<void> _load(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final file in files) {
    final bytes = File(file).readAsBytesSync();
    loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
}
