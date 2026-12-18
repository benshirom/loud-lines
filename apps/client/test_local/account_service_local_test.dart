// AccountService against the local Supabase stack: guest entry, linking an email with a code,
// signing in again, the GUEST-2 move, export and account deletion, through the app's own code.
// Needs `supabase start --workdir .` and the URLs in the environment; see evals/account_client.ps1.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:loudlines/account/account_service.dart';
import 'package:supabase/supabase.dart';

final String _url = Platform.environment['LL_SUPABASE_URL'] ?? '';
final String _key = Platform.environment['LL_SUPABASE_KEY'] ?? '';
final String _mail = Platform.environment['LL_MAILPIT_URL'] ?? '';

/// A fresh client, like a fresh app install on another device.
SupabaseClient _device() => SupabaseClient(
  _url,
  _key,
  authOptions: const AuthClientOptions(
    authFlowType: AuthFlowType.implicit,
    autoRefreshToken: false,
  ),
);

/// Reads the newest 6-digit code sent to [email] after [after] from the local mail catcher.
Future<String> _codeFor(String email, DateTime after) async {
  final http = HttpClient();
  try {
    for (var i = 0; i < 30; i++) {
      final search = await _getJson(
        http,
        '$_mail/api/v1/search?query=${Uri.encodeComponent('to:"$email"')}',
      );
      for (final m in (search['messages'] as List<dynamic>? ?? <dynamic>[])) {
        final message = m as Map<String, dynamic>;
        if (DateTime.parse(message['Created'] as String).isAfter(after)) {
          final full = await _getJson(
            http,
            '$_mail/api/v1/message/${message['ID']}',
          );
          final text = (full['Text'] as String?) ?? '';
          expect(
            text.contains('http'),
            isFalse,
            reason: 'the email must carry only a code',
          );
          final match = RegExp(r'\b(\d{6})\b').firstMatch(text);
          if (match != null) return match.group(1)!;
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
  } finally {
    http.close();
  }
  throw StateError('no code email for $email');
}

/// GETs a URL and parses the JSON body.
Future<Map<String, dynamic>> _getJson(HttpClient http, String url) async {
  final response = await (await http.getUrl(Uri.parse(url))).close();
  return jsonDecode(await response.transform(utf8.decoder).join())
      as Map<String, dynamic>;
}

/// Makes a board through the server function, as the board screen will in Phase 4.
Future<String> _makeBoard(SupabaseClient client, String name) =>
    client.rpc<String>(
      'create_board',
      params: <String, dynamic>{'p_name': name, 'p_kind': 'couple'},
    );

void main() {
  setUpAll(() {
    if (_url.isEmpty || _key.isEmpty || _mail.isEmpty) {
      fail(
        'Set LL_SUPABASE_URL, LL_SUPABASE_KEY and LL_MAILPIT_URL (local stack only).',
      );
    }
    if (!_url.startsWith('http://127.0.0.1')) {
      fail('local stack only, got $_url');
    }
  });

  test('guest -> link email with code -> sign in on another device: same user, same board', () async {
    final phone = _device();
    final accounts = AccountService(phone);
    await accounts.enterAsGuest('Gili');
    expect(accounts.state, AccountState.guest);
    final guestId = accounts.userId;
    final board = await _makeBoard(phone, 'Gili board');

    final email =
        'client-${DateTime.now().microsecondsSinceEpoch}@example.test';
    final sentAt = DateTime.now().subtract(const Duration(seconds: 1));
    expect(await accounts.linkEmail(email), LinkEmailResult.codeSent);
    await expectLater(
      accounts.confirmLinkCode(email, '000000'),
      throwsA(isA<AuthException>()),
    );
    await accounts.confirmLinkCode(email, await _codeFor(email, sentAt));
    expect(accounts.state, AccountState.account);
    expect(accounts.userId, guestId);

    final laptop = _device();
    final laptopAccounts = AccountService(laptop);
    final again = DateTime.now().subtract(const Duration(seconds: 1));
    await laptopAccounts.sendSignInCode(email);
    await laptopAccounts.verifySignInCode(email, await _codeFor(email, again));
    expect(laptopAccounts.userId, guestId);
    final boards = await laptop.from('boards').select('id');
    expect(boards.map((b) => b['id']), contains(board));
  });

  test(
    'GUEST-2: a guest whose email has an account moves their board there',
    () async {
      // The existing account, made on its own device.
      final email =
          'client-owner-${DateTime.now().microsecondsSinceEpoch}@example.test';
      final first = AccountService(_device());
      await first.enterAsGuest('Owner');
      var sentAt = DateTime.now().subtract(const Duration(seconds: 1));
      await first.linkEmail(email);
      await first.confirmLinkCode(email, await _codeFor(email, sentAt));
      final accountId = first.userId;

      // A guest on another device draws a board, then tries that email.
      final device = _device();
      final guest = AccountService(device);
      await guest.enterAsGuest('Guest');
      final board = await _makeBoard(device, 'Guest board');
      expect(await guest.linkEmail(email), LinkEmailResult.emailHasAccount);

      await Future<void>.delayed(
        const Duration(seconds: 2),
      ); // one code email per second per address
      sentAt = DateTime.now().subtract(const Duration(seconds: 1));
      final move = await guest.startMoveToAccount(email: email);
      final moved = await guest.finishMoveWithEmailCode(
        move,
        await _codeFor(email, sentAt),
      );
      expect(moved, 1);
      expect(guest.userId, accountId);
      final owned = await device
          .from('boards')
          .select('id, owner_id')
          .eq('id', board);
      expect(owned.single['owner_id'], accountId);
    },
  );

  test('GUEST-2: a move that cannot finish brings the guest back, then works on retry', () async {
    final email =
        'client-retry-${DateTime.now().microsecondsSinceEpoch}@example.test';
    final first = AccountService(_device());
    await first.enterAsGuest('Owner');
    var sentAt = DateTime.now().subtract(const Duration(seconds: 1));
    await first.linkEmail(email);
    await first.confirmLinkCode(email, await _codeFor(email, sentAt));
    final accountId = first.userId;

    final device = _device();
    final guest = AccountService(device);
    await guest.enterAsGuest('Guest');
    final guestId = guest.userId;
    final board = await _makeBoard(device, 'Guest board');
    expect(await guest.linkEmail(email), LinkEmailResult.emailHasAccount);

    // The account sign-in works, but the transfer code is refused (as if it ran out).
    await Future<void>.delayed(const Duration(seconds: 2));
    sentAt = DateTime.now().subtract(const Duration(seconds: 1));
    final move = await guest.startMoveToAccount(email: email);
    final broken = PendingMove(
      '0' * 64,
      email,
      guestRefreshToken: move.guestRefreshToken,
    );
    await expectLater(
      guest.finishMoveWithEmailCode(broken, await _codeFor(email, sentAt)),
      throwsA(isA<MoveNeedsRestart>()),
    );
    expect(
      guest.state,
      AccountState.guest,
      reason: 'the guest is back on this device',
    );
    expect(guest.userId, guestId);
    final stillGuests = await device
        .from('boards')
        .select('owner_id')
        .eq('id', board);
    expect(
      stillGuests.single['owner_id'],
      guestId,
      reason: 'nothing moved, nothing lost',
    );

    // Starting over works.
    await Future<void>.delayed(const Duration(seconds: 2));
    sentAt = DateTime.now().subtract(const Duration(seconds: 1));
    final again = await guest.startMoveToAccount(email: email);
    expect(
      await guest.finishMoveWithEmailCode(again, await _codeFor(email, sentAt)),
      1,
    );
    expect(guest.userId, accountId);
    expect(guest.pendingMove, isNull);
  });

  test('export holds own data, and deleting the account signs out (board deletion: pgTAP)', () async {
    final device = _device();
    final accounts = AccountService(device);
    await accounts.enterAsGuest('Dana');
    final board = await _makeBoard(device, 'Dana board');

    final data = await accounts.exportData();
    expect((data['profile'] as Map<String, dynamic>)['display_name'], 'Dana');
    expect((data['boards'] as List<dynamic>).single['id'], board);
    expect((await accounts.featureFlags())['apple_sign_in'], isFalse);

    await accounts.deleteAccount();
    expect(accounts.state, AccountState.signedOut);
  });
}
