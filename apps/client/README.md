# Loud Lines client

The Flutter app for Android, iOS and Windows. Entry point: `lib/main.dart`.

## Run locally (Windows machine of this project)

- Windows: `flutter run -d windows`
- Android: Gradle fails inside the Claude Code sandbox, so builds run from the terminal panel
  through the scripts in `C:\dev\tools` (see `docs/STATE.md`).

## Checks

```
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

The same checks run in CI: `.github/workflows/ci.yml`.
