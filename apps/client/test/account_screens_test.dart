// Tests for the welcome and account screens: flows, error texts, layout, touch size, direction.
// Owns a fake AccountService that records calls; no network is used.
// Run with: flutter test test/account_screens_test.dart

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase/supabase.dart';

import 'package:loudlines/account/account_service.dart';
import 'package:loudlines/app_version.dart';
import 'package:loudlines/design/components.dart';
import 'package:loudlines/design/tokens.dart';
import 'package:loudlines/l10n/strings.dart';
import 'package:loudlines/platform/file_export.dart';
import 'package:loudlines/screens/account_screen.dart';
import 'package:loudlines/screens/welcome_screen.dart';

/// One client for all tests, made outside the fake-async zone so its refresh timer does not leak.
late final SupabaseClient testClient;

/// A sign-in source that is only there so the Google button can show.
class StubSource implements IdTokenSource {
  @override
  Future<IdTokenResult?> getIdToken() async => null;
}

/// An AccountService that records calls and never touches the network.
class FakeAccounts extends AccountService {
  FakeAccounts({
    this.fakeState = AccountState.guest,
    this.linkResult = LinkEmailResult.codeSent,
    this.codeError,
    this.serverFlags = const <String, bool>{},
    super.google,
  }) : super(testClient);

  /// What featureFlags() answers, as the server's switches would.
  final Map<String, bool> serverFlags;

  @override
  Future<Map<String, bool>> featureFlags() async => serverFlags;

  final AccountState fakeState;
  final LinkEmailResult linkResult;

  /// Thrown by every call that takes a code.
  final Object? codeError;
  final List<String> calls = <String>[];

  @override
  AccountState get state => fakeState;

  @override
  Future<void> enterAsGuest(String name) async => calls.add('guest:$name');

  @override
  Future<void> sendSignInCode(String email) async => calls.add('send:$email');

  @override
  Future<void> verifySignInCode(String email, String code) async {
    calls.add('verify:$email:$code');
    if (codeError != null) throw codeError!;
  }

  @override
  Future<LinkEmailResult> linkEmail(String email) async {
    calls.add('link:$email');
    return linkResult;
  }

  @override
  Future<void> confirmLinkCode(String email, String code) async {
    calls.add('confirm:$email:$code');
    if (codeError != null) throw codeError!;
  }

  @override
  Future<PendingMove> startMoveToAccount({String? email}) async {
    calls.add('startMove:$email');
    return PendingMove('transfer', email);
  }

  @override
  Future<int> finishMoveWithEmailCode(PendingMove move, String code) async {
    calls.add('finishMove:$code');
    if (codeError != null) throw codeError!;
    return 3;
  }

  @override
  Future<int> signInWithGoogle() async {
    calls.add('google');
    return 0;
  }

  @override
  Future<void> signOut() async => calls.add('signOut');

  @override
  Future<void> deleteAccount() async => calls.add('delete');

  @override
  Future<Map<String, dynamic>> exportData() async {
    calls.add('export');
    return <String, dynamic>{'boards': <String>[]};
  }

  /// The people the fake server says this user blocked.
  List<BlockedPerson> blocked = <BlockedPerson>[];

  @override
  Future<List<BlockedPerson>> blockedPeople() async {
    calls.add('blocked');
    return List<BlockedPerson>.of(blocked);
  }

  @override
  Future<bool> unblockPerson(String userId) async {
    calls.add('unblock:$userId');
    blocked.removeWhere((p) => p.userId == userId);
    return true;
  }

  /// The device fields of the last support message.
  Map<String, Object?>? supportDevice;

  /// Thrown by contactSupport when set.
  Object? supportError;

  @override
  Future<void> contactSupport(String text, Map<String, Object?> device) async {
    calls.add('support:$text');
    supportDevice = device;
    if (supportError != null) throw supportError!;
  }
}

/// A GUEST-2 move whose claim fails after the account sign-in, as on a network drop.
/// The first claim fails with [firstClaimError]; a retry gives [retryResult].
class FailingMoveAccounts extends FakeAccounts {
  FailingMoveAccounts({required this.firstClaimError, this.retryResult})
    : super(linkResult: LinkEmailResult.emailHasAccount);

  final Object firstClaimError;

  /// What a retry returns; null means the retry throws [MoveNeedsRestart].
  final int? retryResult;
  AccountState _now = AccountState.guest;

  @override
  AccountState get state => _now;

  @override
  Future<int> finishMoveWithEmailCode(PendingMove move, String code) async {
    calls.add('finishMove:$code');
    _now = AccountState.account; // the sign-in worked
    pendingMove = move;
    if (firstClaimError is MoveNeedsRestart) _now = AccountState.guest;
    throw firstClaimError;
  }

  @override
  Future<int> claimMove(PendingMove move) async {
    calls.add('retry');
    final result = retryResult;
    if (result == null) {
      _now = AccountState.guest;
      pendingMove = null;
      throw const MoveNeedsRestart();
    }
    pendingMove = null;
    return result;
  }
}

/// Pumps a screen inside the same scaffolding as the app.
Future<void> pumpScreen(
  WidgetTester tester,
  Widget screen,
  AppLanguage language, {
  Size size = const Size(412, 915),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    WidgetsApp(
      color: Ink.black,
      debugShowCheckedModeBanner: false,
      pageRouteBuilder: <T>(RouteSettings settings, WidgetBuilder builder) =>
          PageRouteBuilder<T>(
            settings: settings,
            pageBuilder: (context, _, _) => builder(context),
          ),
      locale: language.locale,
      supportedLocales: <Locale>[for (final l in AppLanguage.values) l.locale],
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppWidgetsLocalizations.delegate,
      ],
      builder: (context, child) => StringsScope(
        strings: language == AppLanguage.he ? Strings.he : Strings.en,
        child: Directionality(
          textDirection: language.direction,
          child: DefaultTextStyle(
            style: const TextStyle(color: Ink.black),
            child: child!,
          ),
        ),
      ),
      home: screen,
    ),
  );
  await tester.pumpAndSettle();
}

/// Types into the n-th text field on the page.
Future<void> typeInto(WidgetTester tester, int index, String text) async {
  await tester.enterText(find.byType(EditableText).at(index), text);
  await tester.pump();
}

/// Taps something by its visible text and lets the call finish.
Future<void> tapText(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => testClient = SupabaseClient('http://127.0.0.1:1', 'test'));
  tearDownAll(() => testClient.dispose());

  setUp(() {
    // Clipboard.setData needs a platform answer; nothing real is touched.
    final messenger =
        TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      return null;
    });
  });

  const en = Strings.en;

  group('WelcomeScreen', () {
    testWidgets(
      'sign-in step offers Google only with the source and the server switch',
      (tester) async {
        const on = <String, bool>{'google_sign_in': true};
        Future<void> openEmailStep(
          FakeAccounts accounts,
          void Function() onIn,
        ) async {
          await pumpScreen(
            tester,
            WelcomeScreen(
              key: UniqueKey(),
              accounts: accounts,
              onSignedIn: onIn,
            ),
            AppLanguage.en,
          );
          await tapText(tester, en.haveAccount);
        }

        await openEmailStep(
          FakeAccounts(fakeState: AccountState.signedOut, serverFlags: on),
          () {},
        );
        expect(
          find.text(en.continueGoogle),
          findsNothing,
          reason: 'no Google in this build',
        );
        await openEmailStep(
          FakeAccounts(fakeState: AccountState.signedOut, google: StubSource()),
          () {},
        );
        expect(
          find.text(en.continueGoogle),
          findsNothing,
          reason: 'server switch off',
        );

        final accounts = FakeAccounts(
          fakeState: AccountState.signedOut,
          google: StubSource(),
          serverFlags: on,
        );
        var signedIn = 0;
        await openEmailStep(accounts, () => signedIn++);
        expect(find.text(en.continueGoogle), findsOneWidget);
        await tapText(tester, en.continueGoogle);
        expect(accounts.calls, <String>['google']);
        expect(signedIn, 1);
      },
    );

    testWidgets(
      'a tap on a field that already has focus still shows the keyboard',
      (tester) async {
        await pumpScreen(
          tester,
          WelcomeScreen(
            accounts: FakeAccounts(fakeState: AccountState.signedOut),
            onSignedIn: () {},
          ),
          AppLanguage.en,
        );
        // The name field took focus by itself; on a phone the keyboard may not have come up.
        tester.testTextInput.log.clear();
        await tester.tap(find.byType(EditableText));
        await tester.pump();
        expect(
          tester.testTextInput.log.map((c) => c.method),
          contains('TextInput.show'),
        );
      },
    );

    testWidgets('guest name is trimmed, then onSignedIn is called', (
      tester,
    ) async {
      final accounts = FakeAccounts(fakeState: AccountState.signedOut);
      var signedIn = 0;
      await pumpScreen(
        tester,
        WelcomeScreen(accounts: accounts, onSignedIn: () => signedIn++),
        AppLanguage.en,
      );
      await typeInto(tester, 0, '  Dana  ');
      await tapText(tester, en.startDrawing);
      expect(accounts.calls, <String>['guest:Dana']);
      expect(signedIn, 1);
    });

    testWidgets('an empty name calls nothing and shows a message', (
      tester,
    ) async {
      final accounts = FakeAccounts(fakeState: AccountState.signedOut);
      var signedIn = 0;
      await pumpScreen(
        tester,
        WelcomeScreen(accounts: accounts, onSignedIn: () => signedIn++),
        AppLanguage.en,
      );
      await typeInto(tester, 0, '   ');
      await tapText(tester, en.startDrawing);
      expect(accounts.calls, isEmpty);
      expect(signedIn, 0);
      expect(find.text(en.nameNeeded), findsOneWidget);
    });

    testWidgets('email code sign-in sends the code, then verifies it', (
      tester,
    ) async {
      final accounts = FakeAccounts(fakeState: AccountState.signedOut);
      var signedIn = 0;
      await pumpScreen(
        tester,
        WelcomeScreen(accounts: accounts, onSignedIn: () => signedIn++),
        AppLanguage.en,
      );
      await tapText(tester, en.haveAccount);
      await typeInto(tester, 0, 'a@b.co');
      await tapText(tester, en.sendCode);
      await typeInto(tester, 0, '123456');
      await tapText(tester, en.signIn);
      expect(accounts.calls, <String>['send:a@b.co', 'verify:a@b.co:123456']);
      expect(signedIn, 1);
    });

    testWidgets('a wrong code shows a human message, not the raw text', (
      tester,
    ) async {
      final accounts = FakeAccounts(
        fakeState: AccountState.signedOut,
        codeError: AuthException(
          'Token has expired or is invalid',
          code: 'otp_expired',
        ),
      );
      var signedIn = 0;
      await pumpScreen(
        tester,
        WelcomeScreen(accounts: accounts, onSignedIn: () => signedIn++),
        AppLanguage.en,
      );
      await tapText(tester, en.haveAccount);
      await typeInto(tester, 0, 'a@b.co');
      await tapText(tester, en.sendCode);
      await typeInto(tester, 0, '000000');
      await tapText(tester, en.signIn);
      expect(signedIn, 0);
      expect(find.text(en.errBadCode), findsOneWidget);
      expect(find.textContaining('Token has expired'), findsNothing);
    });

    testWidgets('Back returns to the name step', (tester) async {
      final accounts = FakeAccounts(fakeState: AccountState.signedOut);
      await pumpScreen(
        tester,
        WelcomeScreen(accounts: accounts, onSignedIn: () {}),
        AppLanguage.en,
      );
      await tapText(tester, en.haveAccount);
      await tapText(tester, en.back);
      expect(find.text(en.startDrawing), findsOneWidget);
    });
  });

  group('AccountScreen', () {
    Widget screen(
      FakeAccounts accounts, {
      Map<String, bool> flags = const <String, bool>{},
      VoidCallback? onSignedOut,
    }) => AccountScreen(
      accounts: accounts,
      flags: flags,
      onClose: () {},
      onSignedOut: onSignedOut ?? () {},
    );

    testWidgets('linkEmail codeSent leads to confirmLinkCode', (tester) async {
      final accounts = FakeAccounts();
      await pumpScreen(tester, screen(accounts), AppLanguage.en);
      await typeInto(tester, 0, 'a@b.co');
      await tapText(tester, en.keepBoards);
      await typeInto(tester, 0, '654321');
      await tapText(tester, en.confirmCode);
      expect(accounts.calls, <String>['link:a@b.co', 'confirm:a@b.co:654321']);
      expect(find.text(en.linked), findsOneWidget);
    });

    testWidgets('emailHasAccount says so, then moves in order', (tester) async {
      final accounts = FakeAccounts(
        linkResult: LinkEmailResult.emailHasAccount,
      );
      await pumpScreen(tester, screen(accounts), AppLanguage.en);
      await typeInto(tester, 0, 'a@b.co');
      await tapText(tester, en.keepBoards);
      expect(find.text(en.emailHasAccountNote), findsOneWidget);
      await tapText(tester, en.moveBoards);
      await typeInto(tester, 0, '111222');
      await tapText(tester, en.moveBoards);
      expect(accounts.calls, <String>[
        'link:a@b.co',
        'startMove:a@b.co',
        'finishMove:111222',
      ]);
      expect(find.text(en.boardsMoved(3)), findsOneWidget);
    });

    testWidgets('a wrong move code shows a human message', (tester) async {
      final accounts = FakeAccounts(
        linkResult: LinkEmailResult.emailHasAccount,
        codeError: AuthException(
          'Token has expired or is invalid',
          code: 'otp_expired',
        ),
      );
      await pumpScreen(tester, screen(accounts), AppLanguage.en);
      await typeInto(tester, 0, 'a@b.co');
      await tapText(tester, en.keepBoards);
      await tapText(tester, en.moveBoards);
      await typeInto(tester, 0, '111222');
      await tapText(tester, en.moveBoards);
      expect(find.text(en.errBadCode), findsOneWidget);
      expect(find.textContaining('Token has expired'), findsNothing);
    });

    testWidgets('a move that fails after sign-in offers to try again', (
      tester,
    ) async {
      final accounts = FailingMoveAccounts(
        firstClaimError: const SocketException('offline'),
        retryResult: 2,
      );
      await pumpScreen(tester, screen(accounts), AppLanguage.en);
      await typeInto(tester, 0, 'a@b.co');
      await tapText(tester, en.keepBoards);
      await tapText(tester, en.moveBoards);
      await typeInto(tester, 0, '111222');
      await tapText(tester, en.moveBoards);
      expect(find.text(en.errNetwork), findsOneWidget);
      expect(find.text(en.moveNotFinished), findsOneWidget);
      await tapText(tester, en.tryAgain);
      expect(accounts.calls.last, 'retry');
      expect(find.text(en.boardsMoved(2)), findsOneWidget);
    });

    testWidgets('a move whose code ran out starts over as the guest', (
      tester,
    ) async {
      final accounts = FailingMoveAccounts(
        firstClaimError: const MoveNeedsRestart(),
      );
      await pumpScreen(tester, screen(accounts), AppLanguage.en);
      await typeInto(tester, 0, 'a@b.co');
      await tapText(tester, en.keepBoards);
      await tapText(tester, en.moveBoards);
      await typeInto(tester, 0, '111222');
      await tapText(tester, en.moveBoards);
      expect(find.text(en.moveRestart), findsOneWidget);
      expect(
        find.text(en.keepBoards),
        findsOneWidget,
        reason: 'back at the email step',
      );
    });

    testWidgets('Google button needs both the source and the flag', (
      tester,
    ) async {
      final flagsOn = <String, bool>{'google_sign_in': true};
      await pumpScreen(
        tester,
        screen(FakeAccounts(), flags: flagsOn),
        AppLanguage.en,
      );
      expect(find.text(en.continueGoogle), findsNothing);

      await pumpScreen(
        tester,
        screen(
          FakeAccounts(google: StubSource()),
          flags: const <String, bool>{'google_sign_in': false},
        ),
        AppLanguage.en,
      );
      expect(find.text(en.continueGoogle), findsNothing);

      final accounts = FakeAccounts(google: StubSource());
      await pumpScreen(
        tester,
        screen(accounts, flags: flagsOn),
        AppLanguage.en,
      );
      expect(find.text(en.continueGoogle), findsOneWidget);
      await tapText(tester, en.continueGoogle);
      expect(accounts.calls, <String>['google']);
    });

    testWidgets('a guest must confirm before signing out', (tester) async {
      final accounts = FakeAccounts();
      var out = 0;
      await pumpScreen(
        tester,
        screen(accounts, onSignedOut: () => out++),
        AppLanguage.en,
      );
      await tapText(tester, en.signOut);
      expect(accounts.calls, isEmpty);
      expect(find.text(en.signOutGuestWarn), findsOneWidget);
      await tapText(tester, en.no);
      expect(accounts.calls, isEmpty);
      await tapText(tester, en.signOut);
      await tapText(tester, en.yes);
      expect(accounts.calls, <String>['signOut']);
      expect(out, 1);
    });

    testWidgets('delete needs the confirm step', (tester) async {
      final accounts = FakeAccounts(fakeState: AccountState.account);
      var out = 0;
      await pumpScreen(
        tester,
        screen(accounts, onSignedOut: () => out++),
        AppLanguage.en,
      );
      await tapText(tester, en.deleteAccount);
      expect(accounts.calls, isEmpty);
      expect(find.text(en.deleteWarn), findsOneWidget);
      await tapText(tester, en.yes);
      expect(accounts.calls, <String>['delete']);
      expect(out, 1);
    });

    testWidgets('an account signs out at once and shows its email', (
      tester,
    ) async {
      final accounts = FakeAccounts(fakeState: AccountState.account);
      var out = 0;
      await pumpScreen(
        tester,
        AccountScreen(
          accounts: accounts,
          flags: const <String, bool>{},
          onClose: () {},
          onSignedOut: () => out++,
          email: 'me@b.co',
        ),
        AppLanguage.en,
      );
      expect(find.text('me@b.co'), findsOneWidget);
      await tapText(tester, en.signOut);
      expect(accounts.calls, <String>['signOut']);
      expect(out, 1);
    });

    testWidgets('blocked list shows names and unblocks one', (tester) async {
      final accounts = FakeAccounts()
        ..blocked = <BlockedPerson>[
          const BlockedPerson('u-omer', 'Omer'),
          const BlockedPerson('u-noa', 'Noa'),
        ];
      await pumpScreen(tester, screen(accounts), AppLanguage.en);
      await tapText(tester, en.blockedPeople);
      expect(find.text('Omer'), findsOneWidget);
      expect(find.text('Noa'), findsOneWidget);
      expect(find.bySemanticsLabel(en.unblockLabel('Omer')), findsOneWidget);
      await tester.tap(find.bySemanticsLabel(en.unblockLabel('Omer')));
      await tester.pumpAndSettle();
      expect(
        accounts.calls,
        containsAllInOrder(<String>['blocked', 'unblock:u-omer']),
      );
      expect(find.text('Omer'), findsNothing);
      expect(find.text('Noa'), findsOneWidget);
      expect(find.text(en.unblockedDone('Omer')), findsOneWidget);
    });

    testWidgets('an empty blocked list says so', (tester) async {
      final accounts = FakeAccounts();
      await pumpScreen(tester, screen(accounts), AppLanguage.he);
      await tapText(tester, Strings.he.blockedPeople);
      expect(find.text(Strings.he.blockedNone), findsOneWidget);
    });

    testWidgets('support sends the message with device and version', (
      tester,
    ) async {
      final accounts = FakeAccounts();
      await pumpScreen(tester, screen(accounts), AppLanguage.en);
      await tapText(tester, en.contactSupport);
      await tapText(tester, en.supportSend);
      expect(find.text(en.supportEmpty), findsOneWidget);
      expect(accounts.calls.where((c) => c.startsWith('support')), isEmpty);
      await tester.enterText(
        find.byType(EditableText).last,
        ' The widget is empty ',
      );
      await tapText(tester, en.supportSend);
      expect(accounts.calls, contains('support:The widget is empty'));
      expect(accounts.supportDevice?['app_version'], appVersion);
      expect(accounts.supportDevice?['language'], 'en');
      expect(find.text(en.supportSent), findsOneWidget);
    });

    testWidgets('too many support messages shows its text', (tester) async {
      final accounts = FakeAccounts()
        ..supportError = const PostgrestException(message: 'too_many_tickets');
      await pumpScreen(tester, screen(accounts), AppLanguage.he);
      await tapText(tester, Strings.he.contactSupport);
      await tester.enterText(find.byType(EditableText).last, 'שלום');
      await tapText(tester, Strings.he.supportSend);
      expect(find.text(Strings.he.supportTooMany), findsOneWidget);
    });

    testWidgets('export saves a file and shows where it went', (tester) async {
      final accounts = FakeAccounts();
      Map<String, dynamic>? written;
      await pumpScreen(
        tester,
        AccountScreen(
          accounts: accounts,
          flags: const <String, bool>{},
          onClose: () {},
          onSignedOut: () {},
          exportFile: (data) async {
            written = data;
            return const ExportResult('C:\\Downloads\\x.json', shared: false);
          },
        ),
        AppLanguage.en,
      );
      await tapText(tester, en.exportData);
      expect(accounts.calls, <String>['export']);
      expect(written, <String, dynamic>{'boards': <String>[]});
      expect(
        find.text(en.exportSaved('C:\\Downloads\\x.json')),
        findsOneWidget,
      );
    });

    testWidgets('export that was shared says it is ready', (tester) async {
      final accounts = FakeAccounts();
      await pumpScreen(
        tester,
        AccountScreen(
          accounts: accounts,
          flags: const <String, bool>{},
          onClose: () {},
          onSignedOut: () {},
          exportFile: (data) async =>
              const ExportResult('/tmp/x.json', shared: true),
        ),
        AppLanguage.he,
      );
      await tapText(tester, Strings.he.exportData);
      expect(find.text(Strings.he.exportReady), findsOneWidget);
    });
  });

  group('layout', () {
    const sizes = <Size>[Size(412, 915), Size(320, 640), Size(1280, 800)];
    final builders = <String, Widget Function()>{
      'welcome': () => WelcomeScreen(
        accounts: FakeAccounts(fakeState: AccountState.signedOut),
        onSignedIn: () {},
      ),
      'account': () => AccountScreen(
        accounts: FakeAccounts(google: StubSource()),
        flags: const <String, bool>{'google_sign_in': true},
        onClose: () {},
        onSignedOut: () {},
      ),
    };

    /// Checks that nothing overflowed and every control is at least 48x48.
    void expectGoodLayout(WidgetTester tester) {
      expect(tester.takeException(), isNull);
      for (final element in find.byType(Pressable).evaluate()) {
        final size = tester.getSize(find.byWidget(element.widget));
        expect(size.width, greaterThanOrEqualTo(Sizes.touch));
        expect(size.height, greaterThanOrEqualTo(Sizes.touch));
      }
      for (final element in find.byType(ActionBar).evaluate()) {
        final size = tester.getSize(find.byWidget(element.widget));
        expect(size.height, greaterThanOrEqualTo(Sizes.touch));
      }
    }

    for (final language in AppLanguage.values) {
      for (final entry in builders.entries) {
        for (final size in sizes) {
          testWidgets(
            '${entry.key} ${language.name} ${size.width}x${size.height}',
            (tester) async {
              await pumpScreen(tester, entry.value(), language, size: size);
              expectGoodLayout(tester);
            },
          );
        }
        testWidgets('${entry.key} ${language.name} text scale 2.0', (
          tester,
        ) async {
          await pumpScreen(tester, entry.value(), language, textScale: 2);
          expectGoodLayout(tester);
        });
      }
    }

    testWidgets('Hebrew email and code fields are left to right', (
      tester,
    ) async {
      const he = Strings.he;
      await pumpScreen(
        tester,
        WelcomeScreen(
          accounts: FakeAccounts(fakeState: AccountState.signedOut),
          onSignedIn: () {},
        ),
        AppLanguage.he,
      );
      // The name field follows the page direction.
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).textDirection,
        isNull,
      );
      await tapText(tester, he.haveAccount);
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).textDirection,
        TextDirection.ltr,
      );
      await typeInto(tester, 0, 'a@b.co');
      await tapText(tester, he.sendCode);
      final code = tester.widget<EditableText>(find.byType(EditableText));
      expect(code.textDirection, TextDirection.ltr);
      expect(code.keyboardType, TextInputType.number);
    });
  });
}
