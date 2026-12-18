// The first screen: the board itself, with its name, the people on it, and the tool bar.
// Owns the layout of the board page and its small menu; drawing lives in BoardView.
// Used by app.dart as the home screen.

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../board/board_model.dart';
import '../board/board_view.dart';
import '../design/components.dart';
import '../design/icons.dart';
import '../design/tokens.dart';
import '../design/type.dart';
import '../l10n/strings.dart';
import '../line/line_style.dart';

/// The board page. The board is the interface: no welcome, no form.
class BoardScreen extends StatefulWidget {
  const BoardScreen({
    super.key,
    required this.model,
    required this.onInvite,
    required this.onLineLab,
    required this.onSwitchLanguage,
    this.onAccount,
  });

  final BoardModel model;
  final VoidCallback onInvite;
  final VoidCallback onLineLab;
  final VoidCallback onSwitchLanguage;

  /// Opens the account page; null in the demo without a server (no menu item then).
  final VoidCallback? onAccount;

  @override
  State<BoardScreen> createState() => _BoardScreenState();
}

/// Holds whether the menu is open.
class _BoardScreenState extends State<BoardScreen> {
  bool _menuOpen = false;

  /// A short note over the board (for example "clearing needs a connection"), or null.
  String? _notice;
  Timer? _noticeTimer;

  @override
  void dispose() {
    _noticeTimer?.cancel();
    super.dispose();
  }

  /// Shows [text] over the board for 3 seconds.
  void _showNotice(String text) {
    _noticeTimer?.cancel();
    setState(() => _notice = text);
    _noticeTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _notice = null);
    });
  }

  /// Clears the synced board; says so when there is no network.
  Future<void> _clearBoard(Strings strings) async {
    final result = await widget.model.clearBoard();
    if (!mounted) return;
    switch (result) {
      case ClearResult.offline:
        _showNotice(strings.clearNeedsNetwork);
      case ClearResult.refused:
        _showNotice(strings.clearRefused);
      case ClearResult.done:
        break;
    }
  }

  /// Closes the menu if it is open.
  void _closeMenu() {
    if (_menuOpen) setState(() => _menuOpen = false);
  }

  /// Builds header, board and tool bar; the menu slides over the board when open.
  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    // Escape and the Android back button close the menu before anything else.
    return PopScope(
      canPop: !_menuOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closeMenu();
      },
      child: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.escape): _closeMenu,
        },
        child: Focus(
          autofocus: true,
          child: ColoredBox(
            color: Ink.paper,
            child: SafeArea(
              child: Column(
                children: <Widget>[
                  _header(strings),
                  Expanded(
                    child: Stack(
                      children: <Widget>[
                        Positioned.fill(
                          child: BoardView(
                            model: widget.model,
                            empty: ExcludeSemantics(
                              child: Text(
                                strings.emptyBoardSign,
                                textAlign: TextAlign.center,
                                style: TextStyles.sign,
                              ),
                            ),
                          ),
                        ),
                        // While the menu is open, a tap beside it only closes it
                        // and never draws on the board below.
                        if (_menuOpen)
                          Positioned.fill(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: _closeMenu,
                              child: const SizedBox.expand(),
                            ),
                          ),
                        if (_menuOpen) _menu(strings),
                        if (_notice case final notice?)
                          PositionedDirectional(
                            top: Space.s,
                            start: Space.l,
                            end: Space.l,
                            child: Semantics(
                              liveRegion: true,
                              child: Text(
                                notice,
                                textAlign: TextAlign.center,
                                style: TextStyles.body,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  _toolBar(strings),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Board name at the start, people and menu at the end.
  /// Below 260 px (a tiny pane, or very large text) the people dots step aside,
  /// so the name and the menu tab always fit.
  Widget _header(Strings strings) {
    return LayoutBuilder(
      builder: (context, c) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          Space.l,
          Space.s,
          Space.s,
          0,
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Semantics(
                header: true,
                child: ListenableBuilder(
                  listenable: widget.model,
                  builder: (context, _) => Text(
                    widget.model.boardTitle ?? strings.boardName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyles.title,
                  ),
                ),
              ),
            ),
            if (c.maxWidth >= 260)
              ListenableBuilder(
                listenable: widget.model,
                builder: (context, _) => PresenceDots(
                  label: strings.peopleHere(widget.model.friendIsHere),
                  colors: <Color>[
                    BoardModel.me.style.color,
                    if (widget.model.friendIsHere)
                      BoardModel.friend.style.color,
                  ],
                ),
              ),
            const SizedBox(width: Space.s),
            SignTab(
              text: strings.menu,
              open: _menuOpen,
              onTap: () => setState(() => _menuOpen = !_menuOpen),
            ),
          ],
        ),
      ),
    );
  }

  /// Pens, the two erasers and undo along the bottom, in thumb reach.
  Widget _toolBar(Strings strings) {
    final names = <String>[strings.redPen, strings.bluePen, strings.blackPen];
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(color: Ink.black, width: Sizes.border),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.s,
          vertical: Space.s,
        ),
        child: ListenableBuilder(
          listenable: widget.model,
          builder: (context, _) {
            final model = widget.model;
            return Center(
              child: ConstrainedBox(
                // On a wide window the tools stay together, in one hand's reach.
                constraints: const BoxConstraints(maxWidth: 480),
                // Below 300 px the tools shrink instead of overflowing; at phone
                // width and wider they keep their full 48 px touch size.
                child: LayoutBuilder(
                  builder: (context, c) => FittedBox(
                    fit: BoxFit.scaleDown,
                    // At least the bar's width (so the tools spread out), more if they
                    // need it; FittedBox then shrinks the whole row instead of overflowing.
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minWidth: c.maxWidth < 300 ? 300 : c.maxWidth,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: <Widget>[
                          for (var i = 0; i < BoardModel.penColors.length; i++)
                            PenSwatch(
                              style: model.myStyle.withColor(
                                BoardModel.penColors[i],
                              ),
                              label: names[i],
                              selected:
                                  model.tool == Tool.pen &&
                                  model.penColor == BoardModel.penColors[i],
                              onTap: () =>
                                  model.pickPen(BoardModel.penColors[i]),
                            ),
                          StyleSwitch(
                            name: _styleName(strings, model.myStyle),
                            label: strings.lineStyleLabel(
                              _styleName(strings, model.myStyle),
                            ),
                            onTap: model.nextStyle,
                          ),
                          ToolButton(
                            icon: SignIcon.eraser,
                            label: strings.erasePart,
                            selected: model.tool == Tool.erasePart,
                            onTap: () => model.pickEraser(Tool.erasePart),
                          ),
                          ToolButton(
                            icon: SignIcon.eraseLine,
                            label: strings.eraseLine,
                            selected: model.tool == Tool.eraseLine,
                            onTap: () => model.pickEraser(Tool.eraseLine),
                          ),
                          ToolButton(
                            icon: SignIcon.undo,
                            label: strings.undo,
                            onTap: model.undo,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// A plain painted list, pinned to the top end corner of the board.
  Widget _menu(Strings strings) {
    void run(VoidCallback action) {
      setState(() => _menuOpen = false);
      action();
    }

    final items = <(String, VoidCallback)>[
      if (widget.onAccount case final onAccount?)
        (strings.menuAccount, onAccount),
      (strings.menuInvite, widget.onInvite),
      (strings.menuLineLab, widget.onLineLab),
      if (widget.model.synced)
        (strings.menuClearBoard, () => _clearBoard(strings))
      else ...<(String, VoidCallback)>[
        (strings.menuReplayFake, widget.model.replayFriend),
        (strings.menuClearFake, widget.model.clear),
      ],
      (strings.menuLanguage, widget.onSwitchLanguage),
    ];
    return PositionedDirectional(
      top: 0,
      end: Space.s,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 260),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Ink.paper,
            border: Border.all(color: Ink.black, width: Sizes.border),
          ),
          child: IntrinsicWidth(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (final (text, action) in items)
                  Pressable(
                    label: text,
                    onTap: () => run(action),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Space.m,
                        vertical: Space.s,
                      ),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(text, style: TextStyles.body),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The style's name in the app language.
  static String _styleName(Strings strings, LineStyle style) =>
      switch (style.name) {
        'fine liner' => strings.styleFineLiner,
        'marker' => strings.styleMarker,
        _ => strings.styleBrush,
      };
}
