// The board list page: my boards with plan limits, a new board panel and a way to join by code.
// Owns loading the list, the new board panel and the keep-editable choice; all server calls go
// through BoardDirectory. Used by app.dart (home page or opened from the board menu).

import 'package:flutter/widgets.dart';

import '../design/components.dart';
import '../design/icons.dart';
import '../design/tokens.dart';
import '../design/type.dart';
import '../l10n/strings.dart';
import '../l10n/strings_boards.dart';
import '../sync/board_directory.dart';
import '../sync/sync_engine.dart';
import 'account_screen.dart' show PlainTextButton;

/// What went wrong with the last server call.
enum _Problem { none, offline, wrong, noRoom }

/// The list of my boards on paper.
class BoardListScreen extends StatefulWidget {
  const BoardListScreen({
    super.key,
    required this.directory,
    required this.onOpen,
    required this.onJoin,
    this.openBoardId,
    this.onClose,
    this.newBoardName,
  });

  final BoardDirectory directory;
  final void Function(BoardSummary board) onOpen;

  /// Opens the join screen.
  final VoidCallback onJoin;

  /// The board that is open now; it gets an "open now" mark.
  final String? openBoardId;

  /// Null when the list is the home page: then there is no close button.
  final VoidCallback? onClose;

  /// Suggested name for a new board.
  final String? newBoardName;

  @override
  State<BoardListScreen> createState() => _BoardListScreenState();
}

/// Holds the loaded list and plan, the busy state and the new board panel.
class _BoardListScreenState extends State<BoardListScreen> {
  final TextEditingController _name = TextEditingController();
  List<BoardSummary>? _boards;
  PlanInfo? _plan;
  bool _busy = false;
  bool _panelOpen = false;
  bool _nameMissing = false;
  String? _kind;
  _Problem _problem = _Problem.none;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// Runs one server action: shows busy, and turns errors into a problem kind.
  Future<bool> _run(Future<void> Function() action) async {
    if (_busy) return false;
    setState(() {
      _busy = true;
      _problem = _Problem.none;
    });
    var ok = false;
    var problem = _Problem.none;
    try {
      await action();
      ok = true;
    } on OfflineException {
      problem = _Problem.offline;
    } on BoardRefused catch (e) {
      problem = e.code.startsWith('plan_') ? _Problem.noRoom : _Problem.wrong;
    } catch (_) {
      problem = _Problem.wrong;
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _problem = problem;
      });
    }
    return ok;
  }

  /// Loads the boards and the plan together.
  Future<void> _reload() async {
    await _run(_fetch);
  }

  /// Reads both lists from the server and stores them.
  Future<void> _fetch() async {
    final results = await Future.wait<Object>(<Future<Object>>[
      widget.directory.myBoards(),
      widget.directory.myPlan(),
    ]);
    if (!mounted) return;
    _boards = results[0] as List<BoardSummary>;
    _plan = results[1] as PlanInfo;
  }

  /// The owner keeps this view-only board editable, then the list loads again.
  Future<void> _pick(BoardSummary board) async {
    await _run(() async {
      await widget.directory.pickEditable(board.id);
      await _fetch();
    });
  }

  /// Opens the new board panel with the suggested name.
  void _openPanel(PlanInfo plan) {
    final kinds = plan.creatableKinds;
    setState(() {
      _panelOpen = true;
      _nameMissing = false;
      _problem = _Problem.none;
      _kind = kinds.isEmpty ? null : kinds.first;
      _name.text = widget.newBoardName ?? Strings.of(context).boardName;
    });
  }

  /// Makes the board and opens it. A refusal reloads the plan.
  Future<void> _make(PlanInfo plan) async {
    final name = _name.text.trim();
    final kind = _kind;
    if (name.isEmpty || kind == null) {
      setState(() => _nameMissing = true);
      return;
    }
    BoardSummary? made;
    final ok = await _run(() async {
      final id = await widget.directory.createBoard(name, kind);
      made = BoardSummary(
        id: id,
        name: name,
        kind: kind,
        isOwner: true,
        memberCount: 1,
        memberLimit: plan.kinds[kind]!.maxMembers,
        writable: true,
      );
    });
    if (!mounted) return;
    if (ok && made != null) {
      setState(() => _panelOpen = false);
      widget.onOpen(made!);
      return;
    }
    if (_problem == _Problem.noRoom) {
      setState(() => _panelOpen = false);
      await _reloadQuietly();
    }
  }

  /// Reloads the lists but keeps the "no room" message on screen.
  Future<void> _reloadQuietly() async {
    try {
      await _fetch();
    } catch (_) {
      // The message stays; the next reload shows the real state.
    }
    if (mounted) setState(() {});
  }

  /// Builds the page.
  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    return ColoredBox(
      color: Ink.paper,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Padding(
                padding: const EdgeInsets.all(Space.l),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (widget.onClose != null)
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: ToolButton(
                          icon: SignIcon.close,
                          label: strings.close,
                          onTap: widget.onClose!,
                        ),
                      ),
                    Semantics(
                      header: true,
                      child: Text(
                        strings.blTitle,
                        style: TextStyles.sign.copyWith(
                          fontSize: 56,
                          height: 0.9,
                        ),
                      ),
                    ),
                    const SizedBox(height: Space.m),
                    ..._body(strings),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The plan line, the rows, the problem text and the actions.
  List<Widget> _body(Strings strings) {
    final plan = _plan;
    final boards = _boards;
    final loaded = plan != null && boards != null;
    return <Widget>[
      if (_busy && !loaded)
        Semantics(
          liveRegion: true,
          child: Text(strings.blLoading, style: TextStyles.body),
        ),
      if (loaded) ...<Widget>[
        Text(
          strings.blPlanLine(plan.ownedTotal, plan.totalCap),
          style: TextStyles.label,
        ),
        const SizedBox(height: Space.m),
        if (boards.isEmpty)
          Text(strings.blEmpty, style: TextStyles.title)
        else
          for (final board in boards) ..._row(strings, board),
      ],
      if (_problem != _Problem.none) ..._problemPart(strings),
      const SizedBox(height: Space.l),
      if (loaded) ..._actions(strings, plan),
    ];
  }

  /// The text for the last problem, with a retry for connection and other errors.
  List<Widget> _problemPart(Strings strings) {
    final text = switch (_problem) {
      _Problem.offline => strings.blNeedsConnection,
      _Problem.noRoom => strings.blNoRoom,
      _ => strings.blWrong,
    };
    return <Widget>[
      const SizedBox(height: Space.m),
      Semantics(
        liveRegion: true,
        child: Text(
          text,
          style: TextStyles.body.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      if (_problem != _Problem.noRoom)
        PlainTextButton(
          text: strings.tryAgain,
          onTap: _plan == null ? _reload : _reloadAfterError,
        ),
    ];
  }

  /// Retry button: reloads the lists.
  void _reloadAfterError() => _reload();

  /// One board row, with the keep-editable button when it applies.
  List<Widget> _row(Strings strings, BoardSummary board) {
    final openNow = board.id == widget.openBoardId;
    final viewOnly = !board.writable;
    return <Widget>[
      Pressable(
        label: strings.blRowLabel(
          board.name,
          board.memberCount,
          board.memberLimit,
          viewOnly: viewOnly,
          openNow: openNow,
        ),
        onTap: () => widget.onOpen(board),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: Space.s),
          decoration: const BoxDecoration(
            border: Border(
              bottom: BorderSide(color: Ink.black, width: Sizes.border),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                board.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyles.title,
              ),
              const SizedBox(height: Space.xs),
              Text(
                strings.blPeople(board.memberCount, board.memberLimit) +
                    (board.isOwner ? ' · ${strings.blOwner}' : ''),
                style: TextStyles.label,
              ),
              if (viewOnly || openNow) ...<Widget>[
                const SizedBox(height: Space.xs),
                Wrap(
                  spacing: Space.s,
                  runSpacing: Space.xs,
                  children: <Widget>[
                    if (viewOnly) SignTag(text: strings.blViewOnly),
                    if (openNow)
                      SignTag(
                        text: strings.blOpenNow,
                        background: Ink.blue,
                        foreground: Ink.white,
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      if (viewOnly && board.isOwner) ...<Widget>[
        PlainTextButton(
          text: strings.blKeepEditable,
          onTap: () => _pick(board),
        ),
        Text(strings.blKeepExplain, style: TextStyles.label),
      ],
      const SizedBox(height: Space.s),
    ];
  }

  /// The bottom actions, or the new board panel in their place.
  List<Widget> _actions(Strings strings, PlanInfo plan) {
    if (_panelOpen) return _panel(strings, plan);
    final canMake = plan.creatableKinds.isNotEmpty;
    return <Widget>[
      if (canMake)
        ActionBar(text: strings.blNewBoard, onTap: () => _openPanel(plan))
      else
        Text(strings.blPlanFull(plan.totalCap), style: TextStyles.body),
      const SizedBox(height: Space.s),
      PlainTextButton(text: strings.blHaveCode, onTap: widget.onJoin),
    ];
  }

  /// The new board panel: name, kind choice (only with more than one kind) and buttons.
  List<Widget> _panel(Strings strings, PlanInfo plan) {
    final kinds = plan.creatableKinds;
    return <Widget>[
      SignPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SignField(
              label: strings.blNameLabel,
              controller: _name,
              maxLength: 60,
              autofocus: true,
            ),
            if (_nameMissing) ...<Widget>[
              const SizedBox(height: Space.s),
              Semantics(
                liveRegion: true,
                child: Text(
                  strings.blNameNeeded,
                  style: TextStyles.body.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
            if (kinds.length > 1) ...<Widget>[
              const SizedBox(height: Space.m),
              Wrap(
                spacing: Space.s,
                runSpacing: Space.s,
                children: <Widget>[
                  for (final kind in kinds) _kindChip(strings, plan, kind),
                ],
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: Space.m),
      ActionBar(text: strings.blMake, onTap: () => _make(plan)),
      const SizedBox(height: Space.s),
      PlainTextButton(
        text: strings.blCancel,
        onTap: () => setState(() => _panelOpen = false),
      ),
    ];
  }

  /// One kind choice chip.
  Widget _kindChip(Strings strings, PlanInfo plan, String kind) {
    final selected = _kind == kind;
    final text = strings.blKind(kind, plan.kinds[kind]!.maxMembers);
    return Pressable(
      label: text,
      selected: selected,
      onTap: () => setState(() => _kind = kind),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.m,
          vertical: Space.s,
        ),
        decoration: BoxDecoration(
          color: selected ? Ink.black : Ink.paper,
          border: Border.all(color: Ink.black, width: Sizes.border),
        ),
        child: Text(
          text,
          style: TextStyles.body.copyWith(
            fontWeight: FontWeight.w700,
            color: selected ? Ink.paper : Ink.black,
          ),
        ),
      ),
    );
  }
}
