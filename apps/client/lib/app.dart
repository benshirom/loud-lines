// The app shell: language, text direction, and moving between the Phase 2 demo screens.
// Owns app-wide state (language, the demo board) and the start screen chosen for screenshots.
// Used by main.dart and the widget tests.

import 'dart:async';

import 'package:flutter/widgets.dart';

import 'board/board_model.dart';
import 'design/tokens.dart';
import 'l10n/strings.dart';
import 'screens/board_screen.dart';
import 'screens/invite_screen.dart';
import 'screens/line_lab_screen.dart';

/// Which demo state the app opens in. Screenshots and tests pick one;
/// a normal start uses [boardWithFriend].
enum DemoStart { boardEmpty, boardWithFriend, boardDrawing, invite, lineLab }

/// The root widget.
class LoudLinesApp extends StatefulWidget {
  const LoudLinesApp({
    super.key,
    this.start = DemoStart.boardWithFriend,
    this.language,
  });

  final DemoStart start;

  /// Null means: follow the phone or PC language (Hebrew if it is Hebrew, else English).
  final AppLanguage? language;

  @override
  State<LoudLinesApp> createState() => _LoudLinesAppState();
}

/// Holds the language, the demo board and the navigator.
class _LoudLinesAppState extends State<LoudLinesApp> {
  final GlobalKey<NavigatorState> _navigator = GlobalKey<NavigatorState>();
  late AppLanguage _language = widget.language ?? _systemLanguage();
  late final BoardModel _board = _makeBoard();
  Timer? _friendDelay;

  /// Opens the invite or lab screen right away when the demo start asks for it.
  @override
  void initState() {
    super.initState();
    if (widget.start == DemoStart.invite || widget.start == DemoStart.lineLab) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.start == DemoStart.invite ? _openInvite() : _openLineLab();
      });
    }
  }

  @override
  void dispose() {
    _friendDelay?.cancel();
    _board.dispose();
    super.dispose();
  }

  /// Hebrew when the system language is Hebrew, otherwise English.
  static AppLanguage _systemLanguage() {
    final code = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
    return code == 'he' || code == 'iw' ? AppLanguage.he : AppLanguage.en;
  }

  /// The demo board for the chosen start. With a friend, the friend starts
  /// drawing after 3 seconds, so the empty board is seen first.
  BoardModel _makeBoard() {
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
      home: BoardScreen(
        model: _board,
        onInvite: _openInvite,
        onLineLab: _openLineLab,
        onSwitchLanguage: () => setState(
          () => _language = _language == AppLanguage.he
              ? AppLanguage.en
              : AppLanguage.he,
        ),
      ),
    );
  }
}
