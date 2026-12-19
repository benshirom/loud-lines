// The thin bar on top of the Windows pane (Phase 5 step 7): drag strip to move the window, keep on top,
// hide (it stays in the tray, step 8). The pane has no Windows title bar (decision 0006), so this is how a person moves and hides it.
// Used by app.dart on Windows only.

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../design/components.dart';
import '../design/icons.dart';
import '../design/tokens.dart';
import '../l10n/strings.dart';
import '../l10n/strings_pane.dart';
import '../platform/desktop_pane.dart';

/// The pane bar: a drag strip with two buttons (keep on top, hide), on paper with a painted line under it.
class PaneBar extends StatefulWidget {
  const PaneBar({super.key, this.control = const DesktopPaneControl()});

  final DesktopPaneControl control;

  @override
  State<PaneBar> createState() => _PaneBarState();
}

class _PaneBarState extends State<PaneBar> {
  PaneMode _mode = PaneMode.desktop;

  @override
  void initState() {
    super.initState();
    widget.control.mode().then((mode) {
      if (mounted) setState(() => _mode = mode);
    });
    widget.control.onModeChanged = (mode) {
      if (mounted) setState(() => _mode = mode);
    };
  }

  @override
  void dispose() {
    widget.control.onModeChanged = null;
    super.dispose();
  }

  /// Pinned on top and back to the desktop (under other windows).
  Future<void> _togglePin() async {
    final next = _mode == PaneMode.pinned ? PaneMode.desktop : PaneMode.pinned;
    setState(() => _mode = next);
    await widget.control.setMode(next);
  }

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    return Container(
      height: Sizes.touch,
      decoration: const BoxDecoration(
        color: Ink.paper,
        border: Border(
          bottom: BorderSide(width: Sizes.border, color: Ink.black),
        ),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Semantics(
              label: strings.paneMove,
              child: Listener(
                // On press, not on drag: Windows takes over the mouse from here (DesktopPane::StartDrag).
                onPointerDown: (event) {
                  if (event.buttons == kPrimaryMouseButton) {
                    widget.control.startDrag();
                  }
                },
                behavior: HitTestBehavior.opaque,
                child: const _Grip(),
              ),
            ),
          ),
          ToolButton(
            icon: SignIcon.pin,
            label: strings.paneKeepOnTop,
            selected: _mode == PaneMode.pinned,
            onTap: () => _togglePin(),
          ),
          ToolButton(
            icon: SignIcon.close,
            label: strings.paneClose,
            onTap: () => widget.control.hide(),
          ),
        ],
      ),
    );
  }
}

/// Three short painted lines: "you can hold here".
class _Grip extends StatelessWidget {
  const _Grip();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (var i = 0; i < 3; i++)
            Container(
              width: 28,
              height: 2,
              margin: const EdgeInsets.symmetric(vertical: 2),
              color: Ink.black,
            ),
        ],
      ),
    );
  }
}
