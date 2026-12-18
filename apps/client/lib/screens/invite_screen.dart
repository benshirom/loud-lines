// The invite page: a loud red sign, the invite code, and one button to send a link.
// Owns the invite layout only; the code is fake until invites are built in Phase 4.
// Used by app.dart, opened from the board menu.

import 'package:flutter/widgets.dart';

import '../design/components.dart';
import '../design/icons.dart';
import '../design/tokens.dart';
import '../design/type.dart';
import '../l10n/strings.dart';

/// The invite page on signal red.
class InviteScreen extends StatefulWidget {
  const InviteScreen({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  State<InviteScreen> createState() => _InviteScreenState();
}

/// Holds whether the send button was tapped.
class _InviteScreenState extends State<InviteScreen> {
  bool _tapped = false;

  /// Builds the page. Small text sits on paper, not on red, so it keeps enough contrast.
  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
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
                    SignPanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            strings.inviteCodeLabel,
                            style: TextStyles.label,
                          ),
                          const SizedBox(height: Space.xs),
                          // A code is Latin letters and digits: always left to right,
                          // but placed at the start of the reading direction.
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              'K7Q 4M2',
                              textDirection: TextDirection.ltr,
                              style: TextStyles.code,
                              semanticsLabel: 'K 7 Q 4 M 2',
                            ),
                          ),
                          const SizedBox(height: Space.s),
                          Text(strings.codeExpires, style: TextStyles.label),
                        ],
                      ),
                    ),
                    const SizedBox(height: Space.l),
                    ActionBar(
                      text: strings.sendLink,
                      onTap: () => setState(() => _tapped = true),
                    ),
                    if (_tapped) ...<Widget>[
                      const SizedBox(height: Space.s),
                      SignTag(text: strings.linkCopiedFake),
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
}
