// The panel for adding a photo to the board: take a photo or pick one, then put it on.
// Owns the busy state and the error text; the upload itself is done by the caller.
// Used by the board screen, placed over the bottom of the board.

import 'package:flutter/widgets.dart';

import '../design/components.dart';
import '../design/tokens.dart';
import '../design/type.dart';
import '../l10n/strings.dart';
import '../l10n/strings_panels.dart';
import '../platform/photo_picker.dart';
import 'account_screen.dart' show PlainTextButton;

/// A sign panel with the camera and gallery buttons.
class PhotoPanel extends StatefulWidget {
  const PhotoPanel({
    super.key,
    required this.onPicked,
    required this.onCancel,
    this.pick = pickPhotoWithSystem,
    this.camera,
  });

  /// Returns null when the photo was placed, or a short error text to show.
  final Future<String?> Function(PickedPhoto photo) onPicked;
  final VoidCallback onCancel;
  final PickPhoto pick;

  /// Null means use [canUseCamera].
  final bool? camera;

  @override
  State<PhotoPanel> createState() => _PhotoPanelState();
}

/// Holds the busy flag and the text shown after a failure.
class _PhotoPanelState extends State<PhotoPanel> {
  bool _busy = false;
  String? _error;

  /// Opens the picker, then hands the photo to the caller.
  Future<void> _start(PhotoSource source) async {
    if (_busy) return;
    final strings = Strings.of(context);
    setState(() => _error = null);
    PickedPhoto? photo;
    try {
      photo = await widget.pick(source);
    } catch (_) {
      if (mounted) setState(() => _error = strings.photoOpenFailed);
      return;
    }
    if (photo == null || !mounted) return;
    setState(() => _busy = true);
    final error = await widget.onPicked(photo);
    if (mounted) {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  /// Builds the panel; it scrolls when the screen is short.
  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.9;
    final camera = widget.camera ?? canUseCamera;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SignPanel(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Semantics(
                header: true,
                child: Text(strings.photoPanelTitle, style: TextStyles.title),
              ),
              const SizedBox(height: Space.m),
              if (_busy)
                _status(strings.photoPutting)
              else ...<Widget>[
                if (camera)
                  ActionBar(
                    text: strings.photoTake,
                    onTap: () => _start(PhotoSource.camera),
                  ),
                if (camera) const SizedBox(height: Space.s),
                ActionBar(
                  text: strings.photoPick,
                  onTap: () => _start(PhotoSource.gallery),
                ),
              ],
              if (_error != null) _status(_error!),
              const SizedBox(height: Space.s),
              PlainTextButton(
                text: strings.panelCancel,
                onTap: widget.onCancel,
                boxed: true,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// A short text that a screen reader speaks when it appears.
  Widget _status(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.s),
      child: Semantics(
        liveRegion: true,
        child: Text(
          text,
          style: TextStyles.body.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}
