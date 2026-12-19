// The app shell: language, text direction, sign-in, which board is open, and moving between screens.
// Owns app-wide state (language, the board, who is signed in) and the start screen for screenshots.
// Signed in to a server, the board runs on the sync engine (decision 0012) and the board list picks
// which board is open (decision 0013); without a server it is the demo with pretend boards.
// Used by main.dart and the widget tests.

import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'account/account_service.dart';
import 'app_version.dart';
import 'board/board_model.dart';
import 'design/tokens.dart';
import 'l10n/strings.dart';
import 'screens/account_screen.dart';
import 'screens/board_list_screen.dart';
import 'screens/board_screen.dart';
import 'screens/history_screen.dart';
import 'screens/invite_screen.dart';
import 'screens/join_screen.dart';
import 'screens/line_lab_screen.dart';
import 'screens/members_screen.dart';
import 'screens/page_view_screen.dart';
import 'screens/pane_bar.dart';
import 'screens/update_screen.dart';
import 'screens/welcome_screen.dart';
import 'sync/board_directory.dart';
import 'sync/board_opener.dart';
import 'sync/demo_board_directory.dart';
import 'sync/photo_store.dart';
import 'platform/desktop_pane.dart';
import 'widget/device_registration.dart';
import 'widget/widget_host.dart';
import 'widget/widget_publisher.dart';
import 'widget/widget_server.dart';

/// Which demo state the app opens in. Screenshots and tests pick one;
/// a normal start uses [boardWithFriend].
enum DemoStart {
  boardEmpty,
  boardWithFriend,
  boardDrawing,
  invite,
  lineLab,
  boardList,
  join,
  members,
  history,
}

/// What a server check of the open board found.
enum _BoardCheck { mine, gone, unknown }

/// The root widget.
class LoudLinesApp extends StatefulWidget {
  const LoudLinesApp({
    super.key,
    this.start = DemoStart.boardWithFriend,
    this.language,
    this.accounts,
    this.demoDirectory,
    this.windowsPane = false,
  });

  final DemoStart start;

  /// Sign-in and account actions; null in the demo with no server.
  final AccountService? accounts;

  /// The pretend boards of the demo; tests may pass their own. Ignored with [accounts].
  final DemoBoardDirectory? demoDirectory;

  /// True in the Windows app: the pane bar (move, keep on top, close) sits on top (decision 0006).
  final bool windowsPane;

  /// Null means: follow the phone or PC language (Hebrew if it is Hebrew, else English).
  final AppLanguage? language;

  @override
  State<LoudLinesApp> createState() => _LoudLinesAppState();
}

/// Holds the language, the board, the open board's id and name, and the navigator.
class _LoudLinesAppState extends State<LoudLinesApp>
    with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigator = GlobalKey<NavigatorState>();
  late AppLanguage _language = widget.language ?? _systemLanguage();
  late final BoardModel _board = _makeBoard();
  Timer? _friendDelay;
  StreamSubscription<Object?>? _authChanges;

  /// The user whose boards are shown (synced mode), and a retry after a failed open.
  String? _boardUser;
  Timer? _openRetry;

  /// The server side of the board screens: Supabase when signed in, pretend boards in the demo.
  BoardDirectory? _directory;
  PhotoStore? _photos;

  /// Sends the open board's widget image after a drawing pause (decision 0015); null in the demo.
  WidgetPublisher? _publisher;

  /// This phone's push registration for widgets, after sign-in (does nothing without a push token).
  DeviceRegistration? _devices;

  /// The native widget side (nothing on Windows or in tests).
  final WidgetHost _widgetHost = const ChannelWidgetHost();

  /// A board a widget tap asked to open before anyone was signed in.
  String? _widgetBoardAsked;

  /// The open board, or null while the board list is the home page.
  String? _boardId;
  String? _boardName;

  /// Signed in with no board open (none remembered): the board list is the home page.
  bool _listIsHome = false;

  /// Checks the open board on the server every minute (synced mode): view-only after a plan or
  /// pick change, or removed by the owner (reviewer M2). One check at a time.
  Timer? _checkTimer;
  bool _checking = false;

  /// True when the server says this build is too old (app_config, Phase 6): only the update page shows.
  bool _tooOld = false;

  /// Opens the start screen the demo asks for.
  @override
  void initState() {
    super.initState();
    if (widget.accounts == null) {
      _directory = widget.demoDirectory ?? DemoBoardDirectory();
      _boardId = DemoBoardDirectory.demoBoard.id;
      _boardName = null; // the demo shows the board name in the app language
    }
    // Rebuild when the session changes (signed in, signed out, or expired).
    _authChanges = widget.accounts?.changes.listen((_) {
      if (mounted) setState(() {});
      unawaited(_followSignIn());
    });
    WidgetsBinding.instance.addObserver(this);
    _widgetHost.onOpenBoard = (board) => unawaited(_openFromWidget(board));
    if (widget.windowsPane) {
      // A second start of the app (for example from an invite link) lands here (single instance).
      const DesktopPaneControl().onArgs = _openLink;
    }
    unawaited(_checkVersion());
    unawaited(_followSignIn());
    final opener = switch (widget.start) {
      DemoStart.invite => _openInvite,
      DemoStart.lineLab => _openLineLab,
      DemoStart.boardList => _openBoardList,
      DemoStart.join => _openJoin,
      DemoStart.members => _openMembers,
      DemoStart.history => _openHistory,
      _ => null,
    };
    // Demo screens open only in the demo, never in the signed-in app (review m7).
    if (opener != null && widget.accounts == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => opener());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _friendDelay?.cancel();
    _openRetry?.cancel();
    _authChanges?.cancel();
    _checkTimer?.cancel();
    _publisher?.dispose();
    unawaited(_board.detach());
    _board.dispose();
    super.dispose();
  }

  /// Back in front: send what waits and catch up.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      // Widget rule 1: going to the background sends the waiting widget image now. It was painted while
      // in front: Android does not finish painting in the background.
      _publisher?.setInFront(false);
      unawaited(_publisher?.flush());
    }
    if (state == AppLifecycleState.resumed) {
      unawaited(_board.resume());
      _publisher?.setInFront(true);
      // New widgets or a new push token since last time; images missed while asleep.
      unawaited(_devices?.sync());
      if (_boardId case final board?) unawaited(_checkBoard(board));
    }
  }

  /// Closes the synced board. A waiting widget image is sent first, while the session still works.
  Future<void> _detachBoard() async {
    final publisher = _publisher;
    _publisher = null;
    if (publisher != null) {
      await publisher.flush().timeout(
        const Duration(seconds: 5),
        onTimeout: () {},
      );
      publisher.dispose();
    }
    await _board.detach();
  }

  /// Asks the server for the lowest allowed version of this platform; an older build shows the update
  /// page. A failed read never blocks the app (offline start keeps working).
  Future<void> _checkVersion() async {
    final accounts = widget.accounts;
    if (accounts == null) return;
    final platform = Platform.isAndroid
        ? 'android'
        : Platform.isIOS
        ? 'ios'
        : Platform.isWindows
        ? 'windows'
        : null;
    if (platform == null) return;
    try {
      final minimum = await accounts.minVersion(platform);
      if (minimum != null && versionBelow(appVersion, minimum) && mounted) {
        setState(() => _tooOld = true);
      }
    } catch (_) {
      // No answer: keep going.
    }
  }

  /// The folder for each user's outbox and remembered board.
  Future<Directory> _root() async {
    final support = await getApplicationSupportDirectory();
    return Directory('${support.path}${Platform.pathSeparator}outbox');
  }

  /// When someone signs in: their line style, then the board remembered from last time, or the
  /// board list when there is none. When they sign out: closes the board.
  Future<void> _followSignIn() async {
    final accounts = widget.accounts;
    if (accounts == null) return;
    final user = accounts.userId;
    if (user == _boardUser) return;
    _openRetry?.cancel();
    final hadBoard = _boardUser != null;
    _boardUser =
        user; // set before any wait, so a second auth event does not open twice
    if (hadBoard) await _detachBoard();
    if (_boardUser != user) return;
    if (user == null) {
      _checkTimer?.cancel();
      // Screens of the person who signed out (list, people, history) must not stay open.
      _navigator.currentState?.popUntil((route) => route.isFirst);
      _devices = null;
      // A signed-out phone must not keep showing the boards (widgets forget everything).
      unawaited(_widgetHost.clearAll());
      setState(() {
        _directory = null;
        _photos = null;
        _boardId = null;
        _boardName = null;
        _listIsHome = false;
      });
      return;
    }
    final directory = SupabaseBoardDirectory(accounts.client);
    _directory = directory;
    _photos = SupabasePhotoStore(accounts.client);
    final devices = DeviceRegistration(
      server: SupabaseWidgetServer(accounts.client),
      host: _widgetHost,
    );
    _devices = devices;
    // Review Minor 1: the server forgets this phone before the session ends.
    accounts.beforeSignOut = devices.unregister;
    unawaited(
      _widgetHost.setServer(Uri.parse(accounts.client.rest.url).origin),
    );
    unawaited(devices.sync());
    _board.onTrouble = () {
      if (_boardId case final board?) unawaited(_checkBoard(board));
    };
    _checkTimer?.cancel();
    _checkTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (_boardId case final board? when _board.synced) {
        unawaited(_checkBoard(board));
      }
    });
    _board.onStyleChanged = (key) =>
        unawaited(directory.saveLineStyle(key).catchError((Object _) {}));
    unawaited(_loadStyle(directory, user));
    // A widget tap that started the app opens that board (widget rule 5).
    final asked = _widgetBoardAsked ?? await _widgetHost.takeOpenRequest();
    _widgetBoardAsked = null;
    if (asked != null && _boardUser == user && await _openFromWidget(asked)) {
      return;
    }
    final remembered = await rememberedBoard(await _root(), user);
    if (_boardUser != user || !mounted) return;
    if (remembered == null) {
      setState(() => _listIsHome = true);
      return;
    }
    await _openBoard(remembered.id, remembered.name);
  }

  /// Sets my saved line style on the board (when the server can be reached).
  Future<void> _loadStyle(BoardDirectory directory, String user) async {
    try {
      final key = await directory.lineStyle();
      if (_boardUser == user) _board.setStyleKey(key);
    } on Object {
      // offline: keep the style picked on this device
    }
  }

  /// Opens [boardId] in synced mode (no network needed) and then checks it on the server: still
  /// mine, its current name, and whether it is view-only. [writable] is what the board list knew,
  /// shown until the check answers. In the demo it changes the title and checks the pretend list.
  Future<void> _openBoard(String boardId, String name, {bool? writable}) async {
    final accounts = widget.accounts;
    if (accounts == null) {
      setState(() {
        _boardId = boardId;
        _boardName = name;
        _board
          ..boardTitle = name
          ..viewOnly = writable == false;
      });
      return;
    }
    final user = _boardUser;
    _openRetry?.cancel();
    setState(() {
      _boardId = boardId;
      _boardName = name;
      _listIsHome = false;
    });
    try {
      final opened = await openBoard(
        accounts.client,
        root: await _root(),
        boardId: boardId,
        name: name,
      );
      if (_boardUser != user || _boardId != boardId || !mounted) return;
      await _board.attach(
        opened.session,
        title: opened.name,
        photos: _photos,
        viewOnly: writable == false,
      );
      _publisher?.dispose();
      _publisher = WidgetPublisher(
        engine: opened.session.engine,
        server: SupabaseWidgetServer(accounts.client),
        host: _widgetHost,
        photos: () => _board.photoImages,
        deviceId: () => _devices?.deviceId,
      )..start();
    } on Object {
      // Not opened. A board I was removed from, or one that was deleted, fails here every time:
      // the check closes it and shows the list (reviewer M1). Otherwise try again soon.
      await _detachBoard();
      if (_boardUser != user || _boardId != boardId) return;
      if (await _checkBoard(boardId) == _BoardCheck.gone) return;
      if (_boardUser == user && _boardId == boardId) {
        _openRetry = Timer(
          const Duration(seconds: 15),
          () => _openBoard(boardId, name, writable: writable),
        );
      }
      return;
    }
    unawaited(_checkBoard(boardId));
  }

  /// Asks the server about the open board: gone from my list (left, removed or deleted) -> forget
  /// it and show the list; otherwise its name and whether it is view-only (PLAN-2). Runs after an
  /// open, a refused operation, the board list, app resume and every minute.
  Future<_BoardCheck> _checkBoard(String boardId) async {
    final directory = _directory;
    final user = _boardUser;
    if (directory == null || _checking) return _BoardCheck.unknown;
    _checking = true;
    final List<BoardSummary> boards;
    try {
      boards = await directory.myBoards();
      unawaited(
        _widgetHost.setBoards(<(String, String)>[
          for (final b in boards) (b.id, b.name),
        ]),
      );
    } on Object {
      return _BoardCheck.unknown; // offline: the next trigger checks again
    } finally {
      _checking = false;
    }
    if (_boardId != boardId || _boardUser != user || !mounted) {
      return _BoardCheck.unknown;
    }
    final mine = boards.where((b) => b.id == boardId).firstOrNull;
    if (mine == null) {
      await _closeBoard();
      return _BoardCheck.gone;
    }
    _board
      ..viewOnly = !mine.writable
      ..boardTitle = mine.name;
    setState(() => _boardName = mine.name);
    // Names for the "is drawing" tag and the people dots (step 11: real names, not the demo friend).
    if (widget.accounts != null) {
      try {
        final people = await directory.members(boardId);
        if (_boardId == boardId && _board.synced) {
          _board.setNames(<String, String>{
            for (final p in people) p.userId: p.name,
          });
        }
      } on Object {
        // offline: names come with the next check
      }
    }
    return _BoardCheck.mine;
  }

  /// Closes the open board, forgets it, and makes the board list the home page.
  Future<void> _closeBoard() async {
    final user = _boardUser;
    _openRetry?.cancel();
    await _detachBoard();
    if (user != null) await forgetBoard(await _root(), user);
    if (!mounted) return;
    _navigator.currentState?.popUntil((route) => route.isFirst);
    setState(() {
      _boardId = null;
      _boardName = null;
      _listIsHome = true;
    });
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
      // Synced: no drawing until a board is open, so no line lives only in memory.
      return BoardModel(withFakeFriend: false, waitForBoard: true);
    }
    final model = BoardModel(withFakeFriend: false);
    switch (widget.start) {
      case DemoStart.boardWithFriend:
        _friendDelay = Timer(const Duration(seconds: 3), model.replayFriend);
      case DemoStart.boardDrawing:
        model.addFinished(fakeMyLine());
        model.replayFriend();
      default:
        break;
    }
    return model;
  }

  Strings get _strings => _language == AppLanguage.he ? Strings.he : Strings.en;

  /// Opens the invite page for the open board.
  void _openInvite() {
    final directory = _directory;
    final board = _boardId;
    if (directory == null || board == null) return;
    _push(
      (close) =>
          InviteScreen(onClose: close, directory: directory, boardId: board),
    );
  }

  /// Opens the board list over the board. Back from it, the open board is checked again: the
  /// owner may have picked another board to stay editable there (reviewer M2).
  /// Opens the board a widget was tapped for, if it is still mine. Returns true when it opens.
  Future<bool> _openFromWidget(String boardId) async {
    final directory = _directory;
    if (widget.accounts == null) return false;
    if (directory == null || _boardUser == null) {
      _widgetBoardAsked = boardId; // opened after sign-in
      return false;
    }
    if (_boardId == boardId) return true;
    try {
      final mine = (await directory.myBoards())
          .where((b) => b.id == boardId)
          .firstOrNull;
      if (mine == null || !mounted) return false;
      _navigator.currentState?.popUntil((route) => route.isFirst);
      await _openBoard(mine.id, mine.name, writable: mine.writable);
      return true;
    } on Object {
      return false; // offline: the app opens as usual
    }
  }

  Future<void> _openBoardList() async {
    final directory = _directory;
    if (directory == null) return;
    await _push(
      (close) => BoardListScreen(
        directory: directory,
        openBoardId: _boardId,
        newBoardName: _strings.boardName,
        onClose: close,
        onOpen: _onPickBoard,
        onJoin: _openJoin,
      ),
    );
    if (_boardId case final board? when mounted) unawaited(_checkBoard(board));
  }

  /// A board was picked in the list (or made there): open it and go back to the board.
  void _onPickBoard(BoardSummary board) {
    _navigator.currentState?.popUntil((route) => route.isFirst);
    final isOpen =
        board.id == _boardId && (_board.synced || widget.accounts == null);
    if (isOpen) {
      unawaited(_checkBoard(board.id));
    } else {
      unawaited(_openBoard(board.id, board.name, writable: board.writable));
    }
  }

  /// Opens the join page; a successful join opens that board.
  /// Opens the join page for the first invite code in a second start's command line.
  void _openLink(String commandLine) {
    for (final word in commandLine.split(RegExp(r'\s+'))) {
      final code = parseInviteCode(word.replaceAll('"', ''));
      if (code != null) {
        _openJoin(code: code);
        return;
      }
    }
  }

  void _openJoin({String? code}) {
    final directory = _directory;
    if (directory == null) return;
    _push(
      (close) => JoinScreen(
        directory: directory,
        initialCode: code,
        onClose: close,
        onJoined: (boardId) => unawaited(_onJoined(directory, boardId)),
      ),
    );
  }

  /// After a join: finds the board's name in my list, then opens it.
  Future<void> _onJoined(BoardDirectory directory, String boardId) async {
    var name = _strings.boardName;
    try {
      final boards = await directory.myBoards();
      name = boards.where((b) => b.id == boardId).firstOrNull?.name ?? name;
    } on Object {
      // keep the plain name; _checkBoard sets the real one when it can
    }
    if (!mounted) return;
    _navigator.currentState?.popUntil((route) => route.isFirst);
    await _openBoard(boardId, name);
  }

  /// Opens the people page of the open board.
  void _openMembers() {
    final directory = _directory;
    final board = _boardId;
    if (directory == null || board == null) return;
    _push(
      (close) => MembersScreen(
        directory: directory,
        boardId: board,
        boardName: _boardName ?? _strings.boardName,
        onClose: close,
        onLeft: () => unawaited(_closeBoard()),
      ),
    );
  }

  /// Opens the list of earlier pages of the open board.
  void _openHistory() {
    final directory = _directory;
    final board = _boardId;
    if (directory == null || board == null) return;
    _push(
      (close) => HistoryScreen(
        directory: directory,
        boardId: board,
        onClose: close,
        onOpenPage: (page) => unawaited(_openPage(directory, page)),
      ),
    );
  }

  /// Loads an earlier page and shows it read-only.
  Future<void> _openPage(BoardDirectory directory, HistoryPage page) async {
    final BoardModel model;
    try {
      model = BoardModel.page(
        await directory.pageItems(page.id),
        photos: _photos,
      );
    } on Object {
      return; // offline: the history list stays; a tap tries again
    }
    if (!mounted) return;
    _push(
      (close) =>
          PageViewScreen(model: model, number: page.number, onClose: close),
    );
  }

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

  /// Pushes a full page; it slides up, or simply appears with reduced motion. Ends when the page
  /// is closed.
  Future<void> _push(Widget Function(VoidCallback close) page) {
    final navigator = _navigator.currentState!;
    return navigator.push(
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
        strings: _strings,
        child: Directionality(
          textDirection: _language.direction,
          child: DefaultTextStyle(
            style: const TextStyle(color: Ink.black),
            child: _tooOld
                ? const UpdateScreen()
                : widget.windowsPane
                ? Column(
                    children: <Widget>[
                      const PaneBar(),
                      Expanded(child: child!),
                    ],
                  )
                : child!,
          ),
        ),
      ),
      home: _home(),
    );
  }

  /// The welcome page while nobody is signed in, the board list when no board is open, else the board.
  Widget _home() {
    final accounts = widget.accounts;
    if (accounts != null && accounts.state == AccountState.signedOut) {
      return WelcomeScreen(
        accounts: accounts,
        onSignedIn: () => setState(() {}),
      );
    }
    final directory = _directory;
    if (_listIsHome && directory != null) {
      return BoardListScreen(
        // A new key per user, so a second person never sees the first one's list.
        key: ValueKey<String?>(_boardUser),
        directory: directory,
        newBoardName: _strings.boardName,
        onOpen: _onPickBoard,
        onJoin: _openJoin,
      );
    }
    final hasBoard = _boardId != null;
    return BoardScreen(
      model: _board,
      onInvite: _openInvite,
      // The line lab and the demo friend's items exist only in the demo (step 11).
      onLineLab: accounts == null ? _openLineLab : null,
      onAccount: accounts == null ? null : _openAccount,
      onBoards: directory == null ? null : _openBoardList,
      onMembers: hasBoard ? _openMembers : null,
      onHistory: hasBoard ? _openHistory : null,
      onSwitchLanguage: () => setState(
        () => _language = _language == AppLanguage.he
            ? AppLanguage.en
            : AppLanguage.he,
      ),
    );
  }
}
