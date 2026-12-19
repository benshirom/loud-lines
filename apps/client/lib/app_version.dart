// The app's own version, and the check against the lowest version the server allows (Phase 6).
// Owns the version text; test/app_version_test.dart keeps it equal to pubspec.yaml.
// Used by app.dart (the "please update" screen) and the support message.

/// This build's version (the part before "+" in pubspec.yaml).
const String appVersion = '0.0.1';

/// True when [current] is lower than [minimum]; both look like "1.2.3". A minimum that cannot be read
/// never blocks the app.
bool versionBelow(String current, String minimum) {
  final a = _parts(current);
  final b = _parts(minimum);
  if (a == null || b == null) return false;
  for (var i = 0; i < 3; i++) {
    if (a[i] != b[i]) return a[i] < b[i];
  }
  return false;
}

/// The three numbers of a version, or null.
List<int>? _parts(String version) {
  final match = RegExp(r'^(\d+)\.(\d+)\.(\d+)$').firstMatch(version.trim());
  if (match == null) return null;
  return <int>[for (var i = 1; i <= 3; i++) int.parse(match.group(i)!)];
}
