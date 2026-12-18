// Native Google and Apple sign-in sheets that hand an ID token to AccountService.
// Owns the google_sign_in and sign_in_with_apple calls and the Apple nonce.
// Used by backend.dart when it builds the AccountService; off unless the client ids and flags are set.

import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import 'account_service.dart';

/// Google sign-in on Android and iOS. The server checks the token against the web client id.
class GoogleIdTokenSource implements IdTokenSource {
  GoogleIdTokenSource({required this.webClientId, this.iosClientId});

  /// The "web" OAuth client id; Supabase lists it first in its Google client ids.
  final String webClientId;

  /// The iOS OAuth client id (null on Android).
  final String? iosClientId;

  bool _ready = false;

  /// Opens Google's sheet and returns its ID token, or null when the person closes it.
  @override
  Future<IdTokenResult?> getIdToken() async {
    final google = GoogleSignIn.instance;
    if (!_ready) {
      await google.initialize(
        clientId: iosClientId,
        serverClientId: webClientId,
      );
      _ready = true;
    }
    try {
      final account = await google.authenticate();
      final idToken = account.authentication.idToken;
      return idToken == null ? null : IdTokenResult(idToken: idToken);
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
  }
}

/// Apple sign-in (iOS). Prepared behind the "apple_sign_in" flag until the paid Apple account.
class AppleIdTokenSource implements IdTokenSource {
  /// Opens Apple's sheet with a fresh nonce and returns its ID token, or null when cancelled.
  @override
  Future<IdTokenResult?> getIdToken() async {
    // Apple gets the SHA-256 of the nonce; Supabase gets the raw nonce and compares.
    final rawNonce = _randomNonce();
    try {
      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: <AppleIDAuthorizationScopes>[AppleIDAuthorizationScopes.email],
        nonce: sha256.convert(utf8.encode(rawNonce)).toString(),
      );
      final idToken = credential.identityToken;
      return idToken == null
          ? null
          : IdTokenResult(idToken: idToken, rawNonce: rawNonce);
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) return null;
      rethrow;
    }
  }

  /// 32 random characters from a secure source.
  static String _randomNonce() {
    const chars =
        '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-._';
    final random = Random.secure();
    return List<String>.generate(
      32,
      (_) => chars[random.nextInt(chars.length)],
    ).join();
  }
}
