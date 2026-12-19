// Checks the version compare used by the "please update" screen, and that appVersion equals pubspec.yaml.
// Owns no app code. Run with: flutter test test/app_version_test.dart

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:loudlines/app_version.dart';

void main() {
  test('appVersion is the version in pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(
      r'^version:\s*([0-9.]+)',
      multiLine: true,
    ).firstMatch(pubspec);
    expect(match?.group(1), appVersion);
  });

  test('a lower version is below the minimum, equal or higher is not', () {
    expect(versionBelow('0.0.1', '0.0.2'), isTrue);
    expect(versionBelow('0.9.9', '1.0.0'), isTrue);
    expect(versionBelow('1.2.10', '1.2.9'), isFalse);
    expect(versionBelow('1.2.3', '1.2.3'), isFalse);
    expect(versionBelow('2.0.0', '1.9.9'), isFalse);
  });

  test('a minimum that cannot be read never blocks', () {
    expect(versionBelow('0.0.1', 'latest'), isFalse);
    expect(versionBelow('0.0.1', ''), isFalse);
  });
}
