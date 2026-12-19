// The members page: who is on the board, the owner's remove button, blocking and reporting a person,
// reporting the board (Phase 6), and leaving the board.
// Owns the list layout, the inline confirm steps, and the busy and error states.
// Used by app.dart, opened from the board menu.

import 'package:flutter/widgets.dart';

import '../design/components.dart';
import '../design/icons.dart';
import '../design/tokens.dart';
import '../design/type.dart';
import '../l10n/strings.dart';
import '../l10n/strings_people.dart';
import '../sync/board_directory.dart';
import 'account_screen.dart' show PlainTextButton;

/// Which confirm question is open: removing, blocking or reporting one person, reporting the board, or me leaving.
enum _Confirm { none, remove, block, report, reportBoard, leave }

/// The people on a board, on paper.
class MembersScreen extends StatefulWidget {
  const MembersScreen({
    super.key,
    required this.directory,
    required this.boardId,
    required this.boardName,
    required this.onClose,
    required this.onLeft,
  });

  final BoardDirectory directory;
  final String boardId;
  final String boardName;
  final VoidCallback onClose;

  /// Called after I left the board.
  final VoidCallback onLeft;

  @override
  State<MembersScreen> createState() => _MembersScreenState();
}

/// Holds the member list, the open confirm step, and the busy and error state.
class _MembersScreenState extends State<MembersScreen> {
  List<Member>? _members;
  Object? _failure;
  bool _busy = false;
  _Confirm _confirm = _Confirm.none;
  Member? _target;

  /// A short success line after a block or a report.
  String? _notice;
  Future<void> Function() _lastAction = () async {};

  @override
  void initState() {
    super.initState();
    _run(_load);
  }

  /// Reads the member list.
  Future<void> _load() async {
    final members = await widget.directory.members(widget.boardId);
    if (mounted) setState(() => _members = members);
  }

  /// Runs one server action: shows busy, catches every error into a plain text.
  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    _lastAction = action;
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) _failure = e;
    }
    if (mounted) setState(() => _busy = false);
  }

  /// Removes the chosen person, then reloads the list.
  Future<void> _remove() async {
    final target = _target;
    if (target == null) return;
    await _run(() async {
      await widget.directory.removeMember(widget.boardId, target.userId);
      _confirm = _Confirm.none;
      _target = null;
      await _load();
    });
  }

  /// Leaves the board, then tells the app.
  Future<void> _leave() async {
    var done = false;
    await _run(() async {
      await widget.directory.leave(widget.boardId);
      done = true;
    });
    if (done && mounted) widget.onLeft();
  }

  /// Blocks the chosen person, then reloads the list (they left my boards).
  Future<void> _block(String doneText) async {
    final target = _target;
    if (target == null) return;
    await _run(() async {
      await widget.directory.blockPerson(target.userId);
      _confirm = _Confirm.none;
      _target = null;
      _notice = doneText;
      await _load();
    });
  }

  /// Reports the board, with the chosen person when there is one.
  Future<void> _report(String doneText) async {
    final target = _target;
    await _run(() async {
      await widget.directory.report(widget.boardId, userId: target?.userId);
      _confirm = _Confirm.none;
      _target = null;
      _notice = doneText;
    });
  }

  void _openConfirm(_Confirm kind, [Member? target]) => setState(() {
    _confirm = kind;
    _target = target;
    _failure = null;
    _notice = null;
  });

  void _closeConfirm() => setState(() {
    _confirm = _Confirm.none;
    _target = null;
  });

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
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: ToolButton(
                        icon: SignIcon.close,
                        label: strings.close,
                        onTap: widget.onClose,
                      ),
                    ),
                    Semantics(
                      header: true,
                      child: Text(
                        strings.membersTitle,
                        style: TextStyles.sign.copyWith(
                          fontSize: 56,
                          height: 0.9,
                        ),
                      ),
                    ),
                    const SizedBox(height: Space.xs),
                    Text(widget.boardName, style: TextStyles.label),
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

  /// The status line, the rows and the leave part.
  List<Widget> _body(Strings strings) {
    final members = _members;
    final failure = _failure;
    return <Widget>[
      if (failure != null)
        Semantics(
          liveRegion: true,
          child: Text(strings.peopleErrorText(failure), style: TextStyles.body),
        ),
      if (failure != null && strings.peopleCanRetry(failure))
        PlainTextButton(text: strings.tryAgain, onTap: () => _run(_lastAction)),
      if (members == null && failure == null)
        Text(strings.membersLoading, style: TextStyles.body),
      if (_notice case final notice? when failure == null)
        Semantics(
          liveRegion: true,
          child: SignPanel(child: Text(notice, style: TextStyles.body)),
        ),
      if (_busy && members != null)
        Semantics(
          liveRegion: true,
          child: Text(strings.membersWorking, style: TextStyles.label),
        ),
      if (members != null) ...<Widget>[
        for (final member in members) _row(strings, member, members),
        const SizedBox(height: Space.l),
        ..._reportBoardPart(strings),
        const SizedBox(height: Space.l),
        ..._leavePart(strings, members),
      ],
    ];
  }

  /// One person: name, tags and, for the owner, a remove button or its confirm step.
  Widget _row(Strings strings, Member member, List<Member> members) {
    final iAmOwner = members.any((m) => m.isMe && m.isOwner);
    final name = member.name.isEmpty ? strings.someone : member.name;
    // The confirm step open on this row, if any.
    final asking = _target?.userId == member.userId ? _confirm : _Confirm.none;
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(color: Ink.black, width: Sizes.border),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.s),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              name,
              style: TextStyles.body.copyWith(fontWeight: FontWeight.w700),
            ),
            if (member.isOwner || member.isMe)
              Padding(
                padding: const EdgeInsets.only(top: Space.xs),
                child: Wrap(
                  spacing: Space.xs,
                  runSpacing: Space.xs,
                  children: <Widget>[
                    if (member.isOwner) SignTag(text: strings.tagOwner),
                    if (member.isMe) SignTag(text: strings.tagMe),
                  ],
                ),
              ),
            if (!member.isMe && asking == _Confirm.none)
              Wrap(
                spacing: Space.m,
                children: <Widget>[
                  if (iAmOwner)
                    PlainTextButton(
                      text: strings.removeMember,
                      onTap: () => _openConfirm(_Confirm.remove, member),
                    ),
                  PlainTextButton(
                    text: strings.blockPerson,
                    onTap: () => _openConfirm(_Confirm.block, member),
                  ),
                  PlainTextButton(
                    text: strings.reportPerson,
                    onTap: () => _openConfirm(_Confirm.report, member),
                  ),
                ],
              ),
            if (asking == _Confirm.remove)
              ..._confirmBox(
                strings,
                strings.removeQuestion(name),
                strings.removeMember,
                _remove,
              ),
            if (asking == _Confirm.block)
              ..._confirmBox(
                strings,
                strings.blockQuestion(name),
                strings.blockPerson,
                () => _block(strings.blockedDone(name)),
              ),
            if (asking == _Confirm.report)
              ..._confirmBox(
                strings,
                strings.reportPersonQuestion(name),
                strings.reportSend,
                () => _report(strings.reportSent),
              ),
          ],
        ),
      ),
    );
  }

  /// The "report this board" button, or its question.
  List<Widget> _reportBoardPart(Strings strings) {
    if (_confirm != _Confirm.reportBoard) {
      return <Widget>[
        PlainTextButton(
          text: strings.reportBoard,
          onTap: () => _openConfirm(_Confirm.reportBoard),
        ),
      ];
    }
    return _confirmBox(
      strings,
      strings.reportBoardQuestion,
      strings.reportSend,
      () => _report(strings.reportSent),
    );
  }

  /// The leave button, or its question with what will happen.
  List<Widget> _leavePart(Strings strings, List<Member> members) {
    if (_confirm != _Confirm.leave) {
      return <Widget>[
        PlainTextButton(
          text: strings.leaveBoard,
          onTap: () => _openConfirm(_Confirm.leave),
        ),
      ];
    }
    return _confirmBox(
      strings,
      _leaveQuestion(strings, members),
      strings.leave,
      _leave,
    );
  }

  /// What leaving does, by who I am on this board.
  String _leaveQuestion(Strings strings, List<Member> members) {
    final others = members.where((m) => !m.isMe).toList();
    final iAmOwner = members.any((m) => m.isMe && m.isOwner);
    if (others.isEmpty) return strings.leaveAlone;
    if (!iAmOwner) return strings.leaveMember;
    final heir = others.first.name;
    return strings.leaveOwnerHeir(heir.isEmpty ? strings.someone : heir);
  }

  /// A question with a confirm button and a cancel button.
  List<Widget> _confirmBox(
    Strings strings,
    String question,
    String yesText,
    VoidCallback yes,
  ) {
    return <Widget>[
      SignPanel(child: Text(question, style: TextStyles.body)),
      const SizedBox(height: Space.s),
      Row(
        children: <Widget>[
          Expanded(
            child: PlainTextButton(text: yesText, onTap: yes, boxed: true),
          ),
          const SizedBox(width: Space.s),
          Expanded(
            child: PlainTextButton(
              text: strings.cancel,
              onTap: _closeConfirm,
              boxed: true,
            ),
          ),
        ],
      ),
    ];
  }
}
