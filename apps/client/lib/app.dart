// The app shell: language, text direction, sign-in, and moving between screens.
// Owns app-wide state (language, the board, who is signed in) and the start screen for screenshots.
// Signed in to a server, the board runs on the sync engine (decision 0012); without one it is the demo.
// Used by main.dart and the widget tests.

import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'account/account_service.dart';
import 'board/board_model.dart';
import 'design/tokens.dart';
import 'l10n/strings.dart';
import 'screens/account_screen.dart';
import 'screens/board_screen.dart';
import 'screens/invite_screen.dart';
import 'screens/line_lab_screen.dart';
import 'screens/welcome_screen.dart';
import 'sync/board_opener.dart';

/// Which demo state the app opens in. Screenshots and tests pick one;
/// a normal start uses [boardWithFriend].
enum DemoStart { boardEmpty, boardWithFriend, boardDrawing, invite, lineLab }

/// The root widget.
class LoudLinesApp extends StatefulWidget {
  const LoudLinesApp({
    super.key,
    this.start = DemoStart.boardWithFriend,
    this.language,
    this.accounts,
  });

  final DemoStart start;

  /// Sign-in and account actions; null in the Phase 2 demo with no server.
  final AccountService? accounts;

  /// Null means: follow the phone or PC language (Hebrew if it is Hebrew, else English).
  final AppLanguage? language;

  @override
  State<LoudLinesApp> createState() => _LoudLinesAppState();
}

/// Holds the language, the demo board and the navigator.
class _LoudLinesAppState extends State<LoudLinesApp>
    with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigator = GlobalKey<NavigatorState>();
  late AppLanguage _language = widget.language ?? _systemLanguage();
  late final BoardModel _board = _makeBoard();
  Timer? _friendDelay;
  StreamSubscription<Object?>? _authChanges;

  /// The user whose board is open (or opening) in synced mode, and a retry after a failed open.
  String? _boardUser;
  Timer? _openRetry;

  /// Opens the invite or lab screen right away when the demo start asks for it.
  @override
  void initState() {
    super.initState();
    // Rebuild when the session changes (signed in, signed out, or expired).
    _authChanges = widget.accounts?.changes.listen((_) {
      if (mounted) setState(() {});
      unawaited(_followSignIn());
    });
    WidgetsBinding.instance.addObserver(this);
    unawaited(_followSignIn());
    if (widget.start == DemoStart.invite || widget.start == DemoStart.lineLab) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.start == DemoStart.invite ? _openInvite() : _openLineLab();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _friendDelay?.cancel();
    _openRetry?.cancel();
    _authChanges?.cancel();
    unawaited(_board.detach());
    _board.dispose();
    super.dispose();
  }

  /// Back in front: send what waits and catch up.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_board.resume());
  }

  /// Opens my board on the server when someone signs in, and closes it when they sign out.
  Future<void> _followSignIn() async {
    final accounts = widget.accounts;
    if (accounts == null) return;
    final user = accounts.userId;
    if (user == _boardUser) return;
    _openRetry?.cancel();
    final hadBoard = _boardUser != null;
    _boardUser =
        user; // set before any wait, so a second auth event does not open twice
    if (hadBoard) await _board.detach();
    if (user == null || _boardUser != user) return;
    try {
      final support = await getApplicationSupportDirectory();
      final strings = _language == AppLanguage.he ? Strings.he : Strings.en;
      final opened = await openMyBoard(
        accounts.client,
        root: Directory('${support.path}${Platform.pathSeparator}outbox'),
        newBoardName: strings.boardName,
      );
      if (_boardUser != user || !mounted) return;
      await _board.attach(opened.session, title: opened.name);
    } on Object {
      // No network or server trouble: try again soon. The board stays as it was.
      if (_boardUser == user) {
        _boardUser = null;
        _openRetry = Timer(const Duration(seconds: 15), _followSignIn);
      }
    }
  }

  /// Hebrew when the system language is Hebrew, otherwise English.
  static AppLanguage _systemLanguage() {
    final code = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
    return code == 'he' || code == 'iw' ? AppLanguage.he : AppLanguage.en;
  }

  /// The demo board for the chosen start. With a friend, the friend starts
  /// drawing after 3 seconds, so the empty board is seen first.
  BoardModel _makeBoard() {
    if (widget.accounts != null) {
      // Synced: no drawing until _followSignIn has opened the board, so no line lives only in memory.
      return BoardModel(withFakeFriend: false, waitForBoard: true);
    }
    final model = BoardModel(withFakeFriend: false);
    switch (widget.start) {
      case DemoStart.boardWithFriend:
        _friendDelay = Timer(const Duration(seconds: 3), model.replayFriend);
      case DemoStart.boardDrawing:
        model.addFinished(fakeMyLine());
        model.replayFriend();
      case DemoStart.boardEmpty:
      case DemoStart.invite:
      case DemoStart.lineLab:
        break;
    }
    return model;
  }

  /// Opens the invite page over the board.
  void _openInvite() => _push((close) => InviteScreen(onClose: close));

  /// Opens the account page, with the server's feature flags (all off if they cannot be read).
  Future<void> _openAccount() async {
    final accounts = widget.accounts!;
    final flags = await accounts.featureFlags().catchError(
      (Object _) => <String, bool>{},
    );
    if (!mounted) return;
    _push(
      (close) => AccountScreen(
        accounts: accounts,
        flags: flags,
        onClose: close,
        onSignedOut: () {
          close();
          setState(() {});
        },
      ),
    );
  }

  /// Opens the line lab (a Phase 2 tool, not part of the shipped app).
  void _openLineLab() => _push((close) => LineLabScreen(onClose: close));

  /// Pushes a full page; it slides up, or simply appears with reduced motion.
  void _push(Widget Function(VoidCallback close) page) {
    final navigator = _navigator.currentState!;
    navigator.push(
      PageRouteBuilder<void>(
        transitionDuration: Motion.panel,
        reverseTransitionDuration: Motion.panel,
        pageBuilder: (context, _, _) => page(() => Navigator.of(context).pop()),
        transitionsBuilder: (context, animation, _, child) {
          if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
            return child;
          }
          final curve = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          return SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 1),
              end: Offset.zero,
            ).animate(curve),
            child: child,
          );
        },
      ),
    );
  }

  /// Builds the app; language sets both the texts and the text direction.
  @override
  Widget build(BuildContext context) {
    return WidgetsApp(
      navigatorKey: _navigator,
      title: 'Loud Lines',
      color: Ink.black,
      debugShowCheckedModeBanner: false,
      pageRouteBuilder: <T>(RouteSettings settings, WidgetBuilder builder) =>
          PageRouteBuilder<T>(
            settings: settings,
            pageBuilder: (context, _, _) => builder(context),
          ),
      // The app language is also the Localizations locale, so screen readers use
      // the right voice. AppWidgetsLocalizations gives Hebrew its right-to-left
      // direction; the Directionality below keeps the two in step.
      locale: _language.locale,
      supportedLocales: <Locale>[for (final l in AppLanguage.values) l.locale],
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppWidgetsLocalizations.delegate,
      ],
      builder: (context, child) => StringsScope(
        strings: _language == AppLanguage.he ? Strings.he : Strings.en,
        child: Directionality(
          textDirection: _language.direction,
          child: DefaultTextStyle(
            style: const TextStyle(color: Ink.black),
            child: child!,
          ),
        ),
      ),
      home: _home(),
    );
  }

  /// The welcome page while nobody is signed in to the server, otherwise the board.
  Widget _home() {
    final accounts = widget.accounts;
    if (accounts != null && accounts.state == AccountState.signedOut) {
      return WelcomeScreen(
        accounts: accounts,
        onSignedIn: () => setState(() {}),
      );
    }
    return BoardScreen(
      model: _board,
      onInvite: _openInvite,
      onLineLab: _openLineLab,
      onAccount: accounts == null ? null : _openAccount,
      onSwitchLanguage: () => setState(
        () => _language = _language == AppLanguage.he
            ? AppLanguage.en
            : AppLanguage.he,
      ),
    );
  }
}
