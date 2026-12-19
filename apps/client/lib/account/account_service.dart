// Sign-in and account actions: guest entry, email codes, linking, Google and Apple, the GUEST-2 move,
// account deletion and data export. Owns every call to Supabase Auth and the account server functions.
// Used by the account screens and app.dart; tested against the local stack in test_local/.

import 'package:supabase/supabase.dart';

/// Where the user stands right now.
enum AccountState { signedOut, guest, account }

/// What happened when a guest asked to link an email.
enum LinkEmailResult {
  /// A 6-digit code was sent to the email; confirm it with [AccountService.confirmLinkCode].
  codeSent,

  /// The email already has an account. Offer the GUEST-2 move: [AccountService.startMoveToAccount].
  emailHasAccount,
}

/// An ID token from a native sign-in (Google or Apple), with the raw nonce when one was used.
class IdTokenResult {
  const IdTokenResult({required this.idToken, this.accessToken, this.rawNonce});

  final String idToken;
  final String? accessToken;
  final String? rawNonce;
}

/// Gets an ID token from a native sign-in sheet. Returns null when the person cancels.
/// The Flutter side implements it with google_sign_in or sign_in_with_apple (lib/account/native_sign_in.dart).
abstract interface class IdTokenSource {
  Future<IdTokenResult?> getIdToken();
}

/// A GUEST-2 move that has started: the guest's transfer code, waiting for the account sign-in.
class PendingMove {
  const PendingMove(this.transferCode, this.email, {this.guestRefreshToken});

  /// One-time code from the server; only this guest's session could get it. Lives 10 minutes.
  final String transferCode;

  /// The account's email, when the move goes through an email code (null for Google or Apple).
  final String? email;

  /// The guest's own session, kept until the move is done. Signing in to the account replaces the
  /// guest's session on this device; if the move then cannot finish, this brings the guest back,
  /// so their boards are never stranded under a guest nobody can sign in to (reviewer, Phase 3).
  final String? guestRefreshToken;
}

/// The move's transfer code ran out (or was used) before the boards moved. The app is the guest
/// again, with the boards untouched, and can start the move over.
class MoveNeedsRestart implements Exception {
  const MoveNeedsRestart();
}

/// Someone the user blocked (Phase 6): id and the name they had when the list was read.
class BlockedPerson {
  const BlockedPerson(this.userId, this.name);

  final String userId;
  final String name;
}

/// A sign-in that the person cancelled (closed the Google or Apple sheet).
class SignInCancelled implements Exception {
  const SignInCancelled();
}

/// All sign-in and account actions. Keeps no state of its own besides the Supabase session.
class AccountService {
  AccountService(this._client, {this.google, this.apple});

  final SupabaseClient _client;

  /// Native Google sign-in, or null where it does not exist (Windows, or no client id).
  final IdTokenSource? google;

  /// Native Apple sign-in, or null (only iOS, behind the "apple_sign_in" flag).
  final IdTokenSource? apple;

  GoTrueClient get _auth => _client.auth;

  /// The Supabase client, for the board's sync (board_opener.dart).
  SupabaseClient get client => _client;

  /// The signed-in user's id, or null.
  String? get userId => _auth.currentUser?.id;

  /// Signed out, guest, or account.
  AccountState get state {
    final user = _auth.currentUser;
    if (user == null) return AccountState.signedOut;
    return user.isAnonymous ? AccountState.guest : AccountState.account;
  }

  /// Changes of the session (sign-in, sign-out, linking), for the UI to follow.
  Stream<AuthState> get changes => _auth.onAuthStateChange;

  /// Enters as a guest with only a name. The server makes the profile from it.
  Future<void> enterAsGuest(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(name, 'name', 'must not be empty');
    }
    await _auth.signInAnonymously(data: <String, dynamic>{'name': trimmed});
  }

  /// Sends a sign-in code to an existing account's email. Never makes a new user.
  Future<void> sendSignInCode(String email) =>
      _auth.signInWithOtp(email: email.trim(), shouldCreateUser: false);

  /// Signs in with the emailed code. Replaces any guest session on this device.
  Future<void> verifySignInCode(String email, String code) => _auth.verifyOTP(
    type: OtpType.email,
    email: email.trim(),
    token: code.trim(),
  );

  /// Asks to link an email to the signed-in guest (the user id stays the same).
  /// A code is sent to the email, or the email already has an account (GUEST-2).
  Future<LinkEmailResult> linkEmail(String email) async {
    try {
      await _auth.updateUser(UserAttributes(email: email.trim()));
      return LinkEmailResult.codeSent;
    } on AuthException catch (e) {
      if (e.code == ErrorCode.emailExists.code) {
        return LinkEmailResult.emailHasAccount;
      }
      rethrow;
    }
  }

  /// Confirms the linking code. Afterwards the user is no longer a guest.
  Future<void> confirmLinkCode(String email, String code) => _auth.verifyOTP(
    type: OtpType.emailChange,
    email: email.trim(),
    token: code.trim(),
  );

  /// GUEST-2, step 1 (still signed in as the guest): gets a transfer code and, for email,
  /// sends the account's sign-in code. Keep the result until [finishMoveWithEmailCode].
  Future<PendingMove> startMoveToAccount({String? email}) async {
    final code = await _client.rpc<String>('start_guest_transfer');
    final move = PendingMove(
      code,
      email,
      guestRefreshToken: _auth.currentSession?.refreshToken,
    );
    pendingMove = move;
    if (email != null) await sendSignInCode(email);
    return move;
  }

  /// A move that started and has not finished (for example the network failed after the
  /// account sign-in). The account page offers to try it again with [claimMove].
  PendingMove? pendingMove;

  /// GUEST-2, step 2: signs in to the account with the email code, then moves the guest's
  /// boards, memberships and lines to it in one server transaction. Returns the number moved.
  Future<int> finishMoveWithEmailCode(PendingMove move, String code) async {
    final email = move.email;
    if (email == null) throw StateError('this move does not use an email code');
    await verifySignInCode(email, code);
    return claimMove(move);
  }

  /// Moves the guest's boards to the account that is signed in now. On a network error, call it
  /// again with the same move. If the server refuses the code (ran out or used), the guest's
  /// session comes back and [MoveNeedsRestart] is thrown; nothing was moved or lost.
  Future<int> claimMove(PendingMove move) async {
    try {
      final moved = await _client.rpc<int>(
        'claim_guest_transfer',
        params: <String, dynamic>{'p_token': move.transferCode},
      );
      pendingMove = null;
      return moved;
    } on PostgrestException catch (e) {
      if (!e.message.contains('transfer_code_invalid')) rethrow;
      pendingMove = null;
      final guestToken = move.guestRefreshToken;
      if (guestToken != null) await _auth.setSession(guestToken);
      throw const MoveNeedsRestart();
    }
  }

  /// Google sign-in. A guest gets Google linked to the same user id. If that Google account
  /// already belongs to an account, the guest's boards move there (GUEST-2). Returns boards moved.
  Future<int> signInWithGoogle() =>
      _signInWithIdToken(google, OAuthProvider.google);

  /// Apple sign-in, same as Google. Only offered when the "apple_sign_in" flag is on.
  Future<int> signInWithApple() =>
      _signInWithIdToken(apple, OAuthProvider.apple);

  /// Shared path for Google and Apple: link for a guest, sign in otherwise.
  Future<int> _signInWithIdToken(
    IdTokenSource? source,
    OAuthProvider provider,
  ) async {
    if (source == null) {
      throw StateError('${provider.name} sign-in is not available here');
    }
    final token = await source.getIdToken();
    if (token == null) throw const SignInCancelled();

    if (state != AccountState.guest) {
      await _signInWith(provider, token);
      return 0;
    }
    try {
      await _auth.linkIdentityWithIdToken(
        provider: provider,
        idToken: token.idToken,
        accessToken: token.accessToken,
        nonce: token.rawNonce,
      );
      return 0;
    } on AuthException catch (e) {
      if (e.code != ErrorCode.identityAlreadyExists.code) rethrow;
      // That identity is another account: move the guest there (GUEST-2).
      final move = await startMoveToAccount();
      try {
        await _signInWith(provider, token);
      } on AuthException {
        // The server may refuse a token it already saw; ask the person for a fresh one.
        final fresh = await source.getIdToken();
        if (fresh == null) throw const SignInCancelled();
        await _signInWith(provider, fresh);
      }
      return claimMove(move);
    }
  }

  /// Signs in with an ID token (no linking).
  Future<void> _signInWith(OAuthProvider provider, IdTokenResult token) =>
      _auth.signInWithIdToken(
        provider: provider,
        idToken: token.idToken,
        accessToken: token.accessToken,
        nonce: token.rawNonce,
      );

  /// Runs right before sign-out while the session still works (app.dart: forget this phone's widgets on the server).
  Future<void> Function()? beforeSignOut;

  /// Signs out on this device. A guest who signs out cannot come back, so the UI warns first.
  Future<void> signOut() async {
    try {
      await beforeSignOut?.call().timeout(const Duration(seconds: 5));
    } on Object {
      // Best effort: sign-out must work even offline.
    }
    await _auth.signOut();
  }

  /// Deletes the account on the server (boards go to the longest-standing member), then signs out here.
  Future<void> deleteAccount() async {
    await _client.rpc<void>('delete_my_account');
    await _auth.signOut(scope: SignOutScope.local);
  }

  /// Everything the server stores about the user, as JSON.
  Future<Map<String, dynamic>> exportData() async {
    final data = await _client.rpc<Map<String, dynamic>>('export_my_data');
    return data;
  }

  /// Sends a message to support with [device] (platform, app version, language) attached.
  /// The server allows 5 a day (decision 0016).
  Future<void> contactSupport(String text, Map<String, Object?> device) async {
    await _client.rpc<String>(
      'open_support_ticket',
      params: <String, Object?>{'p_body': text, 'p_device_info': device},
    );
  }

  /// The people this user blocked, newest first.
  Future<List<BlockedPerson>> blockedPeople() async {
    final rows = await _client.rpc<List<dynamic>>('my_blocked_people');
    return <BlockedPerson>[
      for (final row in rows.cast<Map<String, dynamic>>())
        BlockedPerson(row['user_id'] as String, row['display_name'] as String),
    ];
  }

  /// Lifts a block: the person may join the user's boards again. False when there was no block.
  Future<bool> unblockPerson(String userId) => _client.rpc<bool>(
    'unblock_person',
    params: <String, Object?>{'p_user_id': userId},
  );

  /// The lowest app version the server allows on [platform] (android, ios, windows), or null.
  /// Readable before sign-in.
  Future<String?> minVersion(String platform) async {
    final row = await _client
        .from('app_config')
        .select('min_version')
        .eq('platform', platform)
        .maybeSingle();
    return row?['min_version'] as String?;
  }

  /// The server's feature switches (for example "apple_sign_in"). Missing keys are off.
  Future<Map<String, bool>> featureFlags() async {
    final rows = await _client.from('feature_flags').select('key, enabled');
    return <String, bool>{
      for (final row in rows) row['key'] as String: row['enabled'] as bool,
    };
  }
}
