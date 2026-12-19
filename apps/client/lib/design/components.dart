// The app's own small components for direction A: buttons, swatches, tags and panels.
// Owns touch size, focus, pressed state and screen reader labels for each of them.
// Used by every screen. No Material widgets: the look and behavior live here.

import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../line/ink_stroke.dart';
import '../line/line_style.dart';
import 'icons.dart';
import 'tokens.dart';
import 'type.dart';

/// Base for everything tappable: 48 px target, keyboard focus, Enter and Space,
/// a screen reader label, and a short pressed state.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.label,
    required this.onTap,
    required this.child,
    this.selected,
    this.enabled = true,
  });

  /// What a screen reader says for this control.
  final String label;
  final VoidCallback onTap;
  final Widget child;

  /// False makes the control inert and announced as disabled; it keeps its size.
  final bool enabled;

  /// For toggles such as pen swatches; null when it is a plain button.
  final bool? selected;

  @override
  State<Pressable> createState() => _PressableState();
}

/// Holds the pressed and keyboard-focus states.
class _PressableState extends State<Pressable> {
  bool _pressed = false;
  bool _focused = false;

  /// Builds the control with its semantics, focus ring and tap handling.
  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: widget.enabled,
      selected: widget.selected,
      label: widget.label,
      excludeSemantics: true,
      // The child GestureDetector is excluded above, so the tap is given here,
      // or a screen reader could not press the control.
      onTap: widget.enabled ? widget.onTap : null,
      child: FocusableActionDetector(
        onShowFocusHighlight: (on) => setState(() => _focused = on),
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              if (widget.enabled) widget.onTap();
              return null;
            },
          ),
        },
        mouseCursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapCancel: () => setState(() => _pressed = false),
          onTapUp: (_) => setState(() => _pressed = false),
          onTap: widget.enabled ? widget.onTap : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: Sizes.touch,
              minHeight: Sizes.touch,
            ),
            child: DecoratedBox(
              // The keyboard focus ring is a plain painted black outline.
              decoration: BoxDecoration(
                border: _focused
                    ? Border.all(color: Ink.black, width: Sizes.border)
                    : null,
              ),
              child: AnimatedOpacity(
                duration: Motion.quick,
                opacity: _pressed ? 0.6 : 1,
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: widget.child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A pen in the tool bar, shown as a short stroke of the person's own line in
/// that color, not as a flat dot. The selected pen gets a painted underline.
class PenSwatch extends StatelessWidget {
  const PenSwatch({
    super.key,
    required this.style,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  /// The person's line style, already in this pen's color.
  final LineStyle style;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// Builds the stroke sample and the selection mark inside a full touch target.
  @override
  Widget build(BuildContext context) {
    return Pressable(
      label: label,
      selected: selected,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          CustomPaint(
            size: const Size(Sizes.swatch, 26),
            painter: _PenSamplePainter(style),
          ),
          _SelectedMark(on: selected),
        ],
      ),
    );
  }
}

/// Paints a short tick-shaped stroke with the pen's own line code.
class _PenSamplePainter extends CustomPainter {
  _PenSamplePainter(this.style);

  final LineStyle style;

  /// Draws the sample, scaled so a thin pen is still visible at this size.
  @override
  void paint(Canvas canvas, Size size) {
    final sample = InkStroke(
      style: LineStyle(
        name: style.name,
        color: style.color,
        size: math.max(4, style.size * 0.4),
        thinning: style.thinning,
        streamline: 0,
        taperStart: style.taperStart * 0.25,
        taperEnd: style.taperEnd * 0.25,
      ),
      author: 'sample',
    );
    for (var i = 0; i <= 30; i++) {
      final t = i / 30;
      // A small wave across the swatch, in pixels turned into board widths.
      final y = (size.height / 2 + 6 * math.sin(t * math.pi * 2)) / size.width;
      sample.add(InkPoint(0.08 + 0.84 * t, y, i * 12));
    }
    canvas.drawPath(sample.fullPath(size), Paint()..color = style.color);
  }

  @override
  bool shouldRepaint(_PenSamplePainter old) => old.style != style;
}

/// The painted underline that marks the selected pen or tool.
class _SelectedMark extends StatelessWidget {
  const _SelectedMark({required this.on});

  final bool on;

  /// Builds the bar; when off it keeps its space so nothing jumps.
  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: Motion.quick,
      margin: const EdgeInsets.only(top: Space.xs),
      width: 26,
      height: Sizes.border + 1,
      color: on ? Ink.black : const Color(0x00000000),
    );
  }
}

/// A painted sign tab with one word, used in place of a hamburger icon.
class SignTab extends StatelessWidget {
  const SignTab({
    super.key,
    required this.text,
    required this.onTap,
    this.open = false,
  });

  final String text;
  final VoidCallback onTap;

  /// True while what the tab opens is showing; the tab then turns to paper.
  final bool open;

  /// Builds a black tab with paper sign letters, inverted while open.
  @override
  Widget build(BuildContext context) {
    return Pressable(
      label: text,
      selected: open,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.s + 2,
          vertical: 2,
        ),
        decoration: BoxDecoration(
          color: open ? Ink.paper : Ink.black,
          border: Border.all(color: Ink.black, width: Sizes.border),
        ),
        child: Text(
          text,
          maxLines: 1,
          style: TextStyles.title.copyWith(
            fontSize: 24,
            color: open ? Ink.black : Ink.paper,
          ),
        ),
      ),
    );
  }
}

/// The line style switch in the tool bar: the style's name on a framed sign.
/// A word, not a stroke, so it never looks like a fourth pen. A tap picks the next style.
class StyleSwitch extends StatelessWidget {
  const StyleSwitch({
    super.key,
    required this.name,
    required this.label,
    required this.onTap,
  });

  /// The current style's name, for example "מכחול".
  final String name;

  /// What a screen reader says: the style and that a tap changes it.
  final String label;
  final VoidCallback onTap;

  /// Builds the framed name inside a full touch target.
  @override
  Widget build(BuildContext context) {
    return Pressable(
      label: label,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.xs + 2,
          vertical: 2,
        ),
        decoration: BoxDecoration(
          border: Border.all(color: Ink.black, width: Sizes.border),
        ),
        // Grows with the user's text size only up to 1.3, like the icons beside it,
        // so the tool bar keeps every control at full touch size.
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: Text(
            name,
            maxLines: 1,
            style: TextStyles.title.copyWith(fontSize: 22),
          ),
        ),
      ),
    );
  }
}

/// A plain icon button, such as undo or eraser.
class ToolButton extends StatelessWidget {
  const ToolButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected,
    this.enabled = true,
  });

  final SignIcon icon;
  final String label;
  final VoidCallback onTap;
  final bool? selected;

  /// False draws the icon faded and ignores taps.
  final bool enabled;

  /// Builds the icon; a selected tool gets a black underline like a painted mark.
  @override
  Widget build(BuildContext context) {
    return Pressable(
      label: label,
      selected: selected,
      enabled: enabled,
      onTap: onTap,
      child: Opacity(
        opacity: enabled ? 1 : 0.35,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SignIconView(icon),
            _SelectedMark(on: selected == true),
          ],
        ),
      ),
    );
  }
}

/// A flat painted label with square corners, like "Omer is drawing".
class SignTag extends StatelessWidget {
  const SignTag({
    super.key,
    required this.text,
    this.background = Ink.black,
    this.foreground = Ink.paper,
  });

  final String text;
  final Color background;
  final Color foreground;

  /// Builds the label; it never wraps into a tall box.
  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: background,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyles.label.copyWith(color: foreground),
        ),
      ),
    );
  }
}

/// One person shown as a filled dot in their line color.
class PersonDot extends StatelessWidget {
  const PersonDot({super.key, required this.color});

  final Color color;

  /// Builds the dot with a paper rim, so overlapping dots stay apart.
  @override
  Widget build(BuildContext context) {
    return Container(
      width: Sizes.personDot,
      height: Sizes.personDot,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Ink.paper, width: 2),
      ),
    );
  }
}

/// The people on a board as a row of overlapping dots, with one spoken label.
class PresenceDots extends StatelessWidget {
  const PresenceDots({super.key, required this.colors, required this.label});

  final List<Color> colors;

  /// What a screen reader says, such as "On the board: you and Omer".
  final String label;

  /// Builds the row; each dot takes 70% of its width, so the next one overlaps it
  /// in the reading direction (right to left in Hebrew).
  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (var i = 0; i < colors.length; i++)
            Align(
              alignment: AlignmentDirectional.centerStart,
              widthFactor: i == colors.length - 1 ? 1 : 0.7,
              child: PersonDot(color: colors[i]),
            ),
        ],
      ),
    );
  }
}

/// The main call to action: a full-width black bar with paper text.
class ActionBar extends StatelessWidget {
  const ActionBar({super.key, required this.text, required this.onTap});

  final String text;
  final VoidCallback onTap;

  /// Builds the bar; it grows in height when the user picks larger text.
  @override
  Widget build(BuildContext context) {
    return Pressable(
      label: text,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: Sizes.actionBar),
        width: double.infinity,
        color: Ink.black,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(
          horizontal: Space.m,
          vertical: Space.s,
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyles.action,
        ),
      ),
    );
  }
}

/// A paper panel with a painted black border, for codes and small groups.
class SignPanel extends StatelessWidget {
  const SignPanel({super.key, required this.child});

  final Widget child;

  /// Builds the bordered panel.
  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Space.m + Space.xs),
      decoration: BoxDecoration(
        color: Ink.paper,
        border: Border.all(color: Ink.black, width: Sizes.border),
      ),
      child: child,
    );
  }
}

/// A text field in a painted black frame, with its label above it.
/// Plain EditableText inside, so there is no Material look. Emails and codes
/// pass [forceLeftToRight], because they read left to right in Hebrew too.
class SignField extends StatefulWidget {
  const SignField({
    super.key,
    required this.label,
    required this.controller,
    this.keyboardType = TextInputType.text,
    this.forceLeftToRight = false,
    this.autofocus = false,
    this.maxLength,
    this.onSubmitted,
    this.autofillHints,
    this.maxLines = 1,
  });

  /// Shown above the field and read by screen readers.
  final String label;
  final TextEditingController controller;
  final TextInputType keyboardType;
  final bool forceLeftToRight;
  final bool autofocus;

  /// Longest text allowed (for example 40 for a name, 6 for a code).
  final int? maxLength;
  final ValueChanged<String>? onSubmitted;
  final Iterable<String>? autofillHints;

  /// Lines shown; more than 1 makes a message box (Enter adds a line).
  final int maxLines;

  @override
  State<SignField> createState() => _SignFieldState();
}

/// Owns the focus node and repaints the frame when focus changes.
class _SignFieldState extends State<SignField> {
  final FocusNode _focus = FocusNode();
  final GlobalKey<EditableTextState> _editable = GlobalKey<EditableTextState>();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  /// Builds the label, then the framed field. A focused field gets a thicker frame.
  @override
  Widget build(BuildContext context) {
    final focused = _focus.hasFocus;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ExcludeSemantics(child: Text(widget.label, style: TextStyles.label)),
        const SizedBox(height: Space.xs),
        // A Listener, not a GestureDetector: the text inside keeps its own tap (it places the
        // cursor and would win a gesture contest), and every touch on the field still asks for
        // the keyboard. requestKeyboard, not requestFocus: a field that got focus by itself
        // before the phone showed its keyboard is already focused (Ben's phone, 2026-12-19).
        Listener(
          behavior: HitTestBehavior.opaque,
          onPointerUp: (_) => _editable.currentState?.requestKeyboard(),
          child: Container(
            constraints: const BoxConstraints(minHeight: Sizes.touch),
            alignment: AlignmentDirectional.centerStart,
            padding: const EdgeInsets.symmetric(
              horizontal: Space.m,
              vertical: Space.s,
            ),
            decoration: BoxDecoration(
              color: Ink.paper,
              border: Border.all(
                color: Ink.black,
                width: focused ? Sizes.border + 1 : Sizes.border,
              ),
            ),
            child: Semantics(
              label: widget.label,
              textField: true,
              child: EditableText(
                key: _editable,
                controller: widget.controller,
                focusNode: _focus,
                autofocus: widget.autofocus,
                style: TextStyles.body.copyWith(fontSize: 18),
                cursorColor: Ink.black,
                backgroundCursorColor: Ink.black,
                selectionColor: Ink.blue.withValues(alpha: 0.3),
                keyboardType: widget.maxLines > 1
                    ? TextInputType.multiline
                    : widget.keyboardType,
                maxLines: widget.maxLines,
                textDirection: widget.forceLeftToRight
                    ? TextDirection.ltr
                    : null,
                autocorrect: false,
                enableSuggestions: !widget.forceLeftToRight,
                autofillHints: widget.autofillHints,
                inputFormatters: <TextInputFormatter>[
                  if (widget.maxLength != null)
                    LengthLimitingTextInputFormatter(widget.maxLength),
                ],
                onSubmitted: widget.onSubmitted,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
