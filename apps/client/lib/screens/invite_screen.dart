// The invite page: a loud red sign, a real invite code from the server, and a button to send it.
// Owns the invite layout, the busy and error states, and the grouping of the code (K7Q4 M2HX).
// Used by app.dart, opened from the board menu.

import 'package:flutter/widgets.dart';

import '../design/components.dart';
import '../design/icons.dart';
import '../design/tokens.dart';
import '../design/type.dart';
import '../l10n/strings.dart';
import '../l10n/strings_people.dart';
import '../platform/share_text.dart';
import '../sync/board_directory.dart';
import 'account_screen.dart' show PlainTextButton;

/// The invite page on signal red.
class InviteScreen extends StatefulWidget {
  const InviteScreen({
    super.key,
    required this.onClose,
    required this.directory,
    required this.boardId,
    this.share = shareTextWithSystem,
  });

  final VoidCallback onClose;
  final BoardDirectory directory;
  final String boardId;

  /// How the message leaves the app; tests give a fake.
  final ShareText share;

  @override
  State<InviteScreen> createState() => _InviteScreenState();
}

/// Holds the invite, the busy and error state, and whether the text was copied.
class _InviteScreenState extends State<InviteScreen> {
  InviteCode? _invite;
  Object? _failure;
  bool _busy = false;
  bool _copied = false;

  @override
  void initState() {
    super.initState();
    _makeInvite();
  }

  /// "New code": the shown code stops working and a new one is made.
  Future<void> _replaceInvite() => _makeInvite(replace: true);

  /// Gets this board's open code (made earlier in this run of the app, else a new one), or with
  /// [replace] revokes the shown code first; ignores taps while one is on its way.
  Future<void> _makeInvite({bool replace = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failure = null;
      _copied = false;
    });
    try {
      final old = _invite;
      final invite = replace && old != null
          ? await widget.directory.replaceInvite(widget.boardId, old.code)
          : await widget.directory.createInvite(widget.boardId);
      if (!mounted) return;
      setState(() {
        _invite = invite;
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _invite = null;
        _failure = e;
        _busy = false;
      });
    }
  }

  /// Hands the invite message to the share function.
  Future<void> _send() async {
    final invite = _invite;
    if (invite == null) return;
    final strings = Strings.of(context);
    final shared = await widget.share(
      strings.inviteMessage(invite.code, invite.link),
      subject: strings.inviteSubject,
    );
    if (mounted) setState(() => _copied = !shared);
  }

  /// Builds the page. Small text sits on paper, not on red, so it keeps enough contrast.
  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    final invite = _invite;
    return ColoredBox(
      color: Ink.red,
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
                    const SizedBox(height: Space.xl),
                    Semantics(
                      header: true,
                      child: Text(
                        strings.inviteSign,
                        style: TextStyles.sign.copyWith(
                          fontSize: 76,
                          height: 0.85,
                        ),
                      ),
                    ),
                    const SizedBox(height: Space.l),
                    SignPanel(child: _panelContent(strings)),
                    if (invite != null) ...<Widget>[
                      const SizedBox(height: Space.l),
                      ActionBar(text: strings.sendLink, onTap: _send),
                    ],
                    if (_copied) ...<Widget>[
                      const SizedBox(height: Space.s),
                      Semantics(
                        liveRegion: true,
                        child: SignTag(text: strings.inviteCopied),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// What the paper panel holds: the busy text, an error, or the code.
  Widget _panelContent(Strings strings) {
    final invite = _invite;
    final failure = _failure;
    if (failure != null) return _failureView(strings, failure);
    if (invite == null) {
      return Semantics(
        liveRegion: true,
        child: Text(strings.inviteMaking, style: TextStyles.body),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(strings.inviteCodeLabel, style: TextStyles.label),
        const SizedBox(height: Space.xs),
        // A code is Latin letters and digits: always left to right,
        // but placed at the start of the reading direction.
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            groupCode(invite.code),
            textDirection: TextDirection.ltr,
            style: TextStyles.code,
            semanticsLabel: invite.code.split('').join(' '),
          ),
        ),
        const SizedBox(height: Space.xs),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            invite.link,
            textDirection: TextDirection.ltr,
            style: TextStyles.label,
          ),
        ),
        const SizedBox(height: Space.s),
        Text(
          strings.inviteWorksDays(daysLeft(invite.expiresAt)),
          style: TextStyles.label,
        ),
        PlainTextButton(text: strings.inviteNewCode, onTap: _replaceInvite),
      ],
    );
  }

  /// The plain error text and, when trying again can help, a retry button.
  Widget _failureView(Strings strings, Object failure) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Semantics(
          liveRegion: true,
          child: Text(strings.peopleErrorText(failure), style: TextStyles.body),
        ),
        if (strings.peopleCanRetry(failure))
          PlainTextButton(text: strings.tryAgain, onTap: _makeInvite),
      ],
    );
  }
}

/// Splits an 8 character code into two groups of four.
String groupCode(String code) {
  if (code.length <= 4) return code;
  return '${code.substring(0, 4)} ${code.substring(4)}';
}

/// Whole days until [expiresAt], rounded up, at least one.
int daysLeft(DateTime expiresAt) {
  final minutes = expiresAt.difference(DateTime.now()).inMinutes;
  final days = (minutes + 1439) ~/ 1440;
  return days < 1 ? 1 : days;
}
