// The panel for adding text to the board: a text field, a size choice, put and cancel.
// Owns the typed text, the chosen size and the empty-text hint; it never touches the board.
// Used by the board screen, placed over the bottom of the board.

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../design/components.dart';
import '../design/tokens.dart';
import '../design/type.dart';
import '../l10n/strings.dart';
import '../l10n/strings_panels.dart';
import 'account_screen.dart' show PlainTextButton;

/// Text size as a share of the board width.
const double smallTextSize = 0.05;
const double largeTextSize = 0.1;

/// A sign panel where the person types text and picks small or large.
class TextPanel extends StatefulWidget {
  const TextPanel({
    super.key,
    required this.color,
    required this.onDone,
    required this.onCancel,
  });

  /// The current pen color, used for the preview.
  final Color color;

  /// Called with the trimmed text and its size in board widths.
  final void Function(String text, double size) onDone;
  final VoidCallback onCancel;

  @override
  State<TextPanel> createState() => _TextPanelState();
}

/// Holds the text controller, the size and the hint.
class _TextPanelState extends State<TextPanel> {
  final TextEditingController _text = TextEditingController();
  double _size = smallTextSize;
  bool _showHint = false;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// Gives the text to the caller, or shows the hint when nothing is written.
  void _put() {
    final text = _text.text.trim();
    if (text.isEmpty) {
      setState(() => _showHint = true);
      return;
    }
    widget.onDone(text, _size);
  }

  /// Builds the panel; it scrolls when the screen is short.
  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.9;
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): widget.onCancel,
      },
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: SignPanel(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Semantics(
                  header: true,
                  child: Text(strings.textPanelTitle, style: TextStyles.title),
                ),
                const SizedBox(height: Space.m),
                SignField(
                  label: strings.textFieldLabel,
                  controller: _text,
                  autofocus: true,
                  maxLength: 200,
                  onSubmitted: (_) => _put(),
                ),
                _preview(),
                if (_showHint && _text.text.trim().isEmpty) _hint(strings),
                const SizedBox(height: Space.m),
                _sizeChoice(strings),
                const SizedBox(height: Space.m),
                ActionBar(text: strings.textPut, onTap: _put),
                PlainTextButton(
                  text: strings.panelCancel,
                  onTap: widget.onCancel,
                  boxed: true,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The typed text in the pen color and the chosen size.
  Widget _preview() {
    if (_text.text.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: Space.s),
      child: ExcludeSemantics(
        child: Text(
          _text.text.trim(),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyles.title.copyWith(
            color: widget.color,
            fontSize: _size == largeTextSize ? 36 : 24,
          ),
        ),
      ),
    );
  }

  /// The short "write something first" hint, spoken when it appears.
  Widget _hint(Strings strings) {
    return Padding(
      padding: const EdgeInsets.only(top: Space.s),
      child: Semantics(
        liveRegion: true,
        child: Text(
          strings.textEmptyHint,
          style: TextStyles.body.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  /// The two size chips side by side.
  Widget _sizeChoice(Strings strings) {
    return Row(
      children: <Widget>[
        _sizeChip(strings.textSmall, smallTextSize),
        const SizedBox(width: Space.s),
        _sizeChip(strings.textLarge, largeTextSize),
      ],
    );
  }

  /// One size chip; the chosen one is filled black.
  Widget _sizeChip(String label, double size) {
    final chosen = _size == size;
    return Expanded(
      child: Pressable(
        label: label,
        selected: chosen,
        onTap: () => setState(() => _size = size),
        child: Container(
          width: double.infinity,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(vertical: Space.s),
          decoration: BoxDecoration(
            color: chosen ? Ink.black : Ink.paper,
            border: Border.all(color: Ink.black, width: Sizes.border),
          ),
          child: Text(
            label,
            style: TextStyles.body.copyWith(
              fontWeight: FontWeight.w700,
              color: chosen ? Ink.paper : Ink.black,
            ),
          ),
        ),
      ),
    );
  }
}
