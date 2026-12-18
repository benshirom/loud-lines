// End-to-end sign-in on a real app build against the local Supabase stack: enter as a guest,
// open the account page from the board menu, link an email with the emailed code.
// Run with evals/sign_in_app.ps1 (Windows desktop build; needs `supabase start --workdir .`).

import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:loudlines/account/backend.dart';
import 'package:loudlines/app.dart';
import 'package:loudlines/account/account_service.dart';
import 'package:loudlines/l10n/strings.dart';

const String _mail = String.fromEnvironment('LL_MAILPIT_URL');

/// Reads the newest 6-digit code sent to [email] after [after] from the local mail catcher.
Future<String> _codeFor(String email, DateTime after) async {
  final http = HttpClient();
  try {
    for (var i = 0; i < 40; i++) {
      final query = Uri.encodeComponent('to:"$email"');
      final search = await _json(http, '$_mail/api/v1/search?query=$query');
      for (final m in (search['messages'] as List<dynamic>? ?? <dynamic>[])) {
        final message = m as Map<String, dynamic>;
        if (DateTime.parse(message['Created'] as String).isAfter(after)) {
          final full = await _json(
            http,
            '$_mail/api/v1/message/${message['ID']}',
          );
          final match = RegExp(r'\b(\d{6})\b')
              .firstMatch(full['Text'] as String? ?? '');
          if (match != null) return match.group(1)!;
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
  } finally {
    http.close();
  }
  throw StateError('no code email');
}

/// GETs a URL and parses the JSON body.
Future<Map<String, dynamic>> _json(HttpClient http, String url) async {
  final response = await (await http.getUrl(Uri.parse(url))).close();
  return jsonDecode(await response.transform(utf8.decoder).join())
      as Map<String, dynamic>;
}

/// Pumps frames until [finder] shows, for up to [seconds] (network calls are real here).
Future<void> _waitFor(
  WidgetTester tester,
  Finder finder, {
  int seconds = 15,
}) async {
  for (var i = 0; i < seconds * 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isNotEmpty) return;
  }
  final shown = find
      .byType(Text)
      .evaluate()
      .map((e) => (e.widget as Text).data)
      .join(' | ');
  throw StateError('not shown: $finder. On screen: $shown');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const strings = Strings.en;

  testWidgets('guest enters, then links an email with the code', (
    tester,
  ) async {
    final settings = BackendSettings.fromEnvironment();
    expect(
      settings.url.startsWith('http://127.0.0.1'),
      isTrue,
      reason: 'local stack only',
    );
    final accounts = (await connectBackend(settings))!;
    // Start from a clean device: a session saved by an earlier run is refreshed in the
    // background right after start, so let that finish before signing out.
    await Future<void>.delayed(const Duration(seconds: 2));
    await accounts.signOut();
    await Future<void>.delayed(const Duration(seconds: 1));
    expect(accounts.state, AccountState.signedOut);

    await tester.pumpWidget(
      LoudLinesApp(language: AppLanguage.en, accounts: accounts),
    );
    await _waitFor(tester, find.text(strings.startDrawing));

    // Welcome: name, then start drawing.
    await tester.enterText(find.byType(EditableText).first, 'Ben');
    await tester.tap(find.text(strings.startDrawing));
    await _waitFor(tester, find.text(strings.menu));
    expect(accounts.state, AccountState.guest);
    final guestId = accounts.userId;

    // Board menu -> account page.
    await tester.tap(find.text(strings.menu));
    await tester.pumpAndSettle();
    await tester.tap(find.text(strings.menuAccount));
    await _waitFor(tester, find.text(strings.keepBoards));

    // Link an email, then type the emailed code.
    final email = 'app-${DateTime.now().microsecondsSinceEpoch}@example.test';
    final sentAt = DateTime.now().subtract(const Duration(seconds: 1));
    await tester.enterText(find.byType(EditableText).first, email);
    await tester.tap(find.text(strings.keepBoards));
    await _waitFor(tester, find.text(strings.confirmCode));
    final code = await _codeFor(email, sentAt);
    // A real tap focuses the field, as a person does. (showKeyboard alone left the focus
    // on the page here; written down as a Minor in STATE.md.)
    await tester.tap(find.byType(EditableText).first);
    await tester.pump();
    await tester.enterText(find.byType(EditableText).first, code);
    await tester.pump();
    final typed = find
        .byType(EditableText)
        .evaluate()
        .map((e) => (e.widget as EditableText).controller.text.length)
        .toList();
    expect(typed, contains(6), reason: 'code typed into the field: $typed');
    await tester.tap(find.text(strings.confirmCode));
    await _waitFor(tester, find.text(strings.linked));

    expect(accounts.state, AccountState.account);
    expect(accounts.userId, guestId, reason: 'linking keeps the same user id');
  });
}
