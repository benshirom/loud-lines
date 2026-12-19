// One earlier page of a board, read-only: what the board showed when it was cleared (CLEAR-1).
// Owns the page layout only; the page's items come in a read-only BoardModel (BoardModel.page).
// Used by app.dart, opened from the history screen.

import 'package:flutter/widgets.dart';

import '../board/board_model.dart';
import '../board/board_view.dart';
import '../design/components.dart';
import '../design/icons.dart';
import '../design/tokens.dart';
import '../design/type.dart';
import '../l10n/strings.dart';
import '../l10n/strings_board_menu.dart';

/// Shows an earlier page; nothing can be drawn or erased on it.
class PageViewScreen extends StatelessWidget {
  const PageViewScreen({
    super.key,
    required this.model,
    required this.number,
    required this.onClose,
  });

  /// A read-only board made with [BoardModel.page].
  final BoardModel model;

  /// The page number, for the title.
  final int number;
  final VoidCallback onClose;

  /// Builds the title row and the page.
  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    return ColoredBox(
      color: Ink.paper,
      child: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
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
                      child: Text(
                        strings.pageViewTitle(number),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyles.title,
                      ),
                    ),
                  ),
                  ToolButton(
                    icon: SignIcon.close,
                    label: strings.close,
                    onTap: onClose,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: Space.l,
              ),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(strings.pageViewNote, style: TextStyles.label),
              ),
            ),
            Expanded(
              child: BoardView(
                model: model,
                empty: ExcludeSemantics(
                  child: Text(
                    strings.pageViewEmpty,
                    textAlign: TextAlign.center,
                    style: TextStyles.body,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
