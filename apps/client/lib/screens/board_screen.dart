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
import '../l10n/strings_board_menu.dart';
import '../l10n/strings_people.dart';
import '../line/line_style.dart';
import '../platform/photo_picker.dart';
import 'photo_panel.dart';
import 'text_panel.dart';

/// The board page. The board is the interface: no welcome, no form.
class BoardScreen extends StatefulWidget {
  const BoardScreen({
    super.key,
    required this.model,
    required this.onInvite,
    required this.onSwitchLanguage,
    this.onLineLab,
    this.onAccount,
    this.onBoards,
    this.onMembers,
    this.onHistory,
    this.pickPhoto = pickPhotoWithSystem,
  });

  final BoardModel model;
  final VoidCallback onInvite;

  /// Opens the line lab; null in the real app (it is a Phase 2 tool, kept for screenshots only).
  /// Null also hides the demo friend's menu items.
  final VoidCallback? onLineLab;
  final VoidCallback onSwitchLanguage;

  /// Opens the account page; null in the demo without a server (no menu item then).
  final VoidCallback? onAccount;

  /// Open the board list, the people page and the earlier pages; null hides the menu item.
  final VoidCallback? onBoards;
  final VoidCallback? onMembers;
  final VoidCallback? onHistory;

  /// How the photo panel picks a photo (tests pass a fake).
  final PickPhoto pickPhoto;

  @override
  State<BoardScreen> createState() => _BoardScreenState();
}

/// Which panel slides over the bottom of the board.
enum _Panel { none, text, photo }

/// Holds whether the menu or a panel is open.
class _BoardScreenState extends State<BoardScreen> {
  bool _menuOpen = false;
  _Panel _panel = _Panel.none;

  /// A short note over the board (for example "clearing needs a connection"), or null.
  String? _notice;
  Timer? _noticeTimer;

  /// How many refused operations the board page has already told about.
  late int _refusedSeen = widget.model.refusedCount;

  @override
  void initState() {
    super.initState();
    widget.model.addListener(_watchRefusals);
  }

  @override
  void dispose() {
    widget.model.removeListener(_watchRefusals);
    _noticeTimer?.cancel();
    super.dispose();
  }

  /// Says so when the server refused one of my changes for good (it is gone from the outbox).
  void _watchRefusals() {
    final count = widget.model.refusedCount;
    if (count == _refusedSeen) return;
    _refusedSeen = count;
    // Not during the model's notify: the notice changes this widget's state.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showNotice(Strings.of(context).lineRefused);
    });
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

  /// Opens a panel (text or photo) over the bottom of the board.
  void _openPanel(_Panel panel) => setState(() => _panel = panel);

  /// Closes the open panel.
  void _closePanel() => setState(() => _panel = _Panel.none);

  /// Puts the typed text on the board and closes the panel.
  void _putText(String text, double size) {
    if (!widget.model.addText(text, size)) {
      // The board became view-only or is still opening: keep the panel, so the text is not lost.
      _showNotice(Strings.of(context).textNotAdded);
      return;
    }
    _closePanel();
  }

  /// Puts a picked photo on the board; returns an error text, or null when it is placed.
  Future<String?> _putPhoto(PickedPhoto photo, Strings strings) async {
    final result = await widget.model.addPhoto(
      photo.bytes,
      photo.width,
      photo.height,
    );
    switch (result) {
      case PhotoResult.done:
        if (mounted) _closePanel();
        return null;
      case PhotoResult.offline:
        return strings.photoNeedsNetwork;
      case PhotoResult.refused:
        return strings.photoFailed;
    }
  }

  /// The open panel, pinned to the bottom of the board area.
  Widget _panelView(Strings strings) {
    final panel = switch (_panel) {
      _Panel.text => TextPanel(
        color: widget.model.penColor,
        onDone: _putText,
        onCancel: _closePanel,
      ),
      _Panel.photo => PhotoPanel(
        pick: widget.pickPhoto,
        onPicked: (photo) => _putPhoto(photo, strings),
        onCancel: _closePanel,
      ),
      _Panel.none => const SizedBox.shrink(),
    };
    return PositionedDirectional(start: 0, end: 0, bottom: 0, child: panel);
  }

  /// Builds header, board and tool bar; the menu slides over the board when open.
  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    // Escape and the Android back button close the menu before anything else.
    return PopScope(
      canPop: !_menuOpen && _panel == _Panel.none,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_menuOpen) {
          _closeMenu();
        } else {
          _closePanel();
        }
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
                        if (!_menuOpen && _panel != _Panel.none)
                          _panelView(strings),
                        // Positioned must be the Stack's own child, so the builder goes inside it.
                        if (_notice == null)
                          PositionedDirectional(
                            top: Space.s,
                            start: Space.l,
                            end: Space.l,
                            child: ListenableBuilder(
                              listenable: widget.model,
                              builder: (context, _) => widget.model.viewOnly
                                  ? Semantics(
                                      liveRegion: true,
                                      child: Text(
                                        strings.viewOnlyNote,
                                        textAlign: TextAlign.center,
                                        style: TextStyles.body,
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ),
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
                builder: (context, _) {
                  final others = widget.model.othersHere;
                  return PresenceDots(
                    label: strings.peopleOnBoard(<String>[
                      for (final id in others) _personName(strings, id),
                    ]),
                    colors: <Color>[
                      BoardModel.me.style.color,
                      // One dot per other person, at most three, so the header keeps its room.
                      for (final _ in others.take(3))
                        BoardModel.friend.style.color,
                    ],
                  );
                },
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
                            enabled: model.canUndo,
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

    final canAdd = widget.model.canDraw;
    final items = <(String, VoidCallback)>[
      if (widget.onBoards case final onBoards?) (strings.menuBoards, onBoards),
      if (!widget.model.viewOnly) (strings.menuInvite, widget.onInvite),
      if (widget.onMembers case final onMembers?)
        (strings.menuMembers, onMembers),
      if (canAdd) (strings.menuAddText, () => _openPanel(_Panel.text)),
      if (canAdd) (strings.menuAddPhoto, () => _openPanel(_Panel.photo)),
      if (widget.onHistory case final onHistory?)
        (strings.menuHistory, onHistory),
      if (widget.onAccount case final onAccount?)
        (strings.menuAccount, onAccount),
      if (widget.onLineLab case final onLineLab?)
        (strings.menuLineLab, onLineLab),
      if (widget.model.synced) ...<(String, VoidCallback)>[
        // Clearing a view-only board is refused by the server, so it is not offered.
        if (canAdd) (strings.menuClearBoard, () => _clearBoard(strings)),
      ] else if (widget.onLineLab != null) ...<(String, VoidCallback)>[
        // The demo friend's items: only in the demo (no server), never in the real app.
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

  /// A person's name for the header: the demo friend, a name from the members list, or "someone".
  String _personName(Strings strings, String id) {
    if (!widget.model.synced) return strings.friendName;
    return widget.model.nameOf(id) ?? strings.someone;
  }

  /// The style's name in the app language.
  static String _styleName(Strings strings, LineStyle style) =>
      switch (style.name) {
        'fine liner' => strings.styleFineLiner,
        'marker' => strings.styleMarker,
        _ => strings.styleBrush,
      };
}
