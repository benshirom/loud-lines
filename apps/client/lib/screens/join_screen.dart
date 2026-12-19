// The join page: type or paste an invite code or link, and join the board.
// Owns the code check, the busy state and the refusal texts; the server call is BoardDirectory.join.
// Used by app.dart, opened from the board list.

import 'package:flutter/widgets.dart';

import '../design/components.dart';
import '../design/icons.dart';
import '../design/tokens.dart';
import '../design/type.dart';
import '../l10n/strings.dart';
import '../l10n/strings_boards.dart';
import '../sync/board_directory.dart';
import '../sync/sync_engine.dart';

/// The join page on paper.
class JoinScreen extends StatefulWidget {
  const JoinScreen({
    super.key,
    required this.directory,
    required this.onJoined,
    required this.onClose,
    this.initialCode,
  });

  final BoardDirectory directory;
  final void Function(String boardId) onJoined;
  final VoidCallback onClose;

  /// Filled in at the start, for example from a link.
  final String? initialCode;

  @override
  State<JoinScreen> createState() => _JoinScreenState();
}

/// Holds the typed text, the busy state and the message.
class _JoinScreenState extends State<JoinScreen> {
  late final TextEditingController _code = TextEditingController(
    text: widget.initialCode ?? '',
  );
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  /// Checks the format, asks the server, and shows the answer.
  Future<void> _join() async {
    if (_busy) return;
    final strings = Strings.of(context);
    final code = parseInviteCode(_code.text);
    if (code == null) {
      setState(() => _message = strings.joinBadFormat);
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    String? boardId;
    String? message;
    try {
      final result = await widget.directory.join(code);
      if (result.canOpen && result.boardId != null) {
        boardId = result.boardId;
      } else {
        message = _statusText(strings, result.status);
      }
    } on OfflineException {
      message = strings.blNeedsConnection;
    } catch (_) {
      message = strings.blWrong;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = message;
    });
    if (boardId != null) widget.onJoined(boardId);
  }

  /// The plain text for a join answer that did not join.
  String _statusText(Strings strings, JoinStatus status) {
    return switch (status) {
      JoinStatus.boardFull => strings.joinBoardFull,
      JoinStatus.boardViewOnly => strings.joinViewOnly,
      JoinStatus.tooManyTries => strings.joinTooMany,
      _ => strings.joinBadCode,
    };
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
                        strings.joinTitle,
                        style: TextStyles.sign.copyWith(
                          fontSize: 56,
                          height: 0.9,
                        ),
                      ),
                    ),
                    const SizedBox(height: Space.l),
                    SignField(
                      label: strings.joinFieldLabel,
                      controller: _code,
                      forceLeftToRight: true,
                      autofocus: true,
                      onSubmitted: (_) => _join(),
                    ),
                    const SizedBox(height: Space.s),
                    Text(strings.joinHint, style: TextStyles.label),
                    const SizedBox(height: Space.m),
                    ActionBar(text: strings.joinButton, onTap: _join),
                    if (_message != null)
                      Padding(
                        padding: const EdgeInsets.only(top: Space.m),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            _message!,
                            style: TextStyles.body.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
