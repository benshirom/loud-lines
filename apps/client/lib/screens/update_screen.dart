// The "please update" page: shown instead of everything else when this build is older than the lowest
// version the server allows (app_config, set on the admin site). Owns only the page. Used by app.dart.

import 'package:flutter/widgets.dart';

import '../design/tokens.dart';
import '../design/type.dart';
import '../l10n/strings.dart';

/// A paper page with a big sign and one plain sentence. No buttons: the store does the update.
class UpdateScreen extends StatelessWidget {
  const UpdateScreen({super.key});

  /// Builds the page.
  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    return ColoredBox(
      color: Ink.paper,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(Space.l),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Semantics(
                header: true,
                child: Text(
                  strings.updateTitle,
                  style: TextStyles.sign.copyWith(fontSize: 64, height: 0.9),
                ),
              ),
              const SizedBox(height: Space.m),
              Text(strings.updateBody, style: TextStyles.body),
            ],
          ),
        ),
      ),
    );
  }
}
