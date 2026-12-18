// Connects the app to Supabase and builds the AccountService.
// Owns the build-time settings (server URL, public key, Google client ids); none of them is a secret.
// Used by main.dart. With no server URL the app stays in the Phase 2 demo with fake data.

import 'dart:io' show Platform;

import 'package:supabase_flutter/supabase_flutter.dart';

import 'account_service.dart';
import 'native_sign_in.dart';

/// Build-time settings, from --dart-define. Empty means "not set".
class BackendSettings {
  const BackendSettings({
    required this.url,
    required this.publicKey,
    this.googleWebClientId = '',
    this.googleIosClientId = '',
  });

  /// Reads the settings given to `flutter run` or `flutter build` with --dart-define.
  factory BackendSettings.fromEnvironment() => const BackendSettings(
    url: String.fromEnvironment('LL_SUPABASE_URL'),
    publicKey: String.fromEnvironment('LL_SUPABASE_KEY'),
    googleWebClientId: String.fromEnvironment('LL_GOOGLE_WEB_CLIENT_ID'),
    googleIosClientId: String.fromEnvironment('LL_GOOGLE_IOS_CLIENT_ID'),
  );

  final String url;

  /// The publishable (public) key. Never put the secret key in the app.
  final String publicKey;
  final String googleWebClientId;
  final String googleIosClientId;

  /// True when the app should talk to a server instead of showing the demo.
  bool get isSet => url.isNotEmpty && publicKey.isNotEmpty;
}

/// Starts Supabase (with the saved session) and returns the account service, or null in demo mode.
Future<AccountService?> connectBackend(BackendSettings settings) async {
  if (!settings.isSet) return null;
  await Supabase.initialize(
    url: settings.url,
    publishableKey: settings.publicKey,
  );
  return AccountService(
    Supabase.instance.client,
    google: _googleSource(settings),
    apple: Platform.isIOS ? AppleIdTokenSource() : null,
  );
}

/// Native Google sign-in exists on Android and iOS only, and only with a web client id.
IdTokenSource? _googleSource(BackendSettings settings) {
  if (settings.googleWebClientId.isEmpty) return null;
  if (Platform.isAndroid) {
    return GoogleIdTokenSource(webClientId: settings.googleWebClientId);
  }
  if (Platform.isIOS && settings.googleIosClientId.isNotEmpty) {
    return GoogleIdTokenSource(
      webClientId: settings.googleWebClientId,
      iosClientId: settings.googleIosClientId,
    );
  }
  return null;
}
