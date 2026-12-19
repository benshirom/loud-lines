// The history page: the cleared pages of a board, newest first, each one openable to look at.
// Owns the list layout, the busy and error states and the empty text.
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

/// The list of earlier pages on paper.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.directory,
    required this.boardId,
    required this.onOpenPage,
    required this.onClose,
  });

  final BoardDirectory directory;
  final String boardId;
  final void Function(HistoryPage page) onOpenPage;
  final VoidCallback onClose;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

/// Holds the loaded pages and the load state.
class _HistoryScreenState extends State<HistoryScreen> {
  List<HistoryPage>? _pages;
  Object? _failure;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Reads the cleared pages from the server.
  Future<void> _load() async {
    setState(() => _failure = null);
    try {
      final pages = await widget.directory.history(widget.boardId);
      if (mounted) setState(() => _pages = pages);
    } catch (e) {
      if (mounted) setState(() => _failure = e);
    }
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
                        strings.historyTitle,
                        style: TextStyles.sign.copyWith(
                          fontSize: 56,
                          height: 0.9,
                        ),
                      ),
                    ),
                    const SizedBox(height: Space.m),
                    Text(strings.historyHelp, style: TextStyles.body),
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

  /// The list, the empty text, the loading text or the error.
  List<Widget> _body(Strings strings) {
    final failure = _failure;
    final pages = _pages;
    if (failure != null) {
      return <Widget>[
        Semantics(
          liveRegion: true,
          child: Text(strings.peopleErrorText(failure), style: TextStyles.body),
        ),
        if (strings.peopleCanRetry(failure))
          PlainTextButton(text: strings.tryAgain, onTap: _load),
      ];
    }
    if (pages == null) {
      return <Widget>[Text(strings.membersLoading, style: TextStyles.body)];
    }
    if (pages.isEmpty) {
      return <Widget>[
        Semantics(
          liveRegion: true,
          child: Text(strings.historyEmpty, style: TextStyles.body),
        ),
      ];
    }
    return <Widget>[for (final page in pages) _row(strings, page)];
  }

  /// One cleared page: its number and when it was cleared.
  Widget _row(Strings strings, HistoryPage page) {
    final title = strings.historyPage(page.number);
    final when = strings.historyCleared(page.clearedAt.toLocal());
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(color: Ink.black, width: Sizes.border),
        ),
      ),
      child: Pressable(
        label: '$title, $when',
        onTap: () => widget.onOpenPage(page),
        child: SizedBox(
          width: double.infinity,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.s),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: TextStyles.body.copyWith(fontWeight: FontWeight.w700),
                ),
                Text(when, style: TextStyles.label),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
