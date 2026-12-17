// Entry point of the Loud Lines app: starts it and shows an empty board placeholder.
// Owns app startup only; the real board arrives in Phase 4 (see docs/PLAN.md).
// Used by the Flutter runner on every platform, and by test/widget_test.dart.

// Only the base widgets library is used, not Material: the app gets its own
// look in Phase 2, and Material now ships as a separate package anyway.
import 'package:flutter/widgets.dart';

/// Starts the app.
void main() {
  runApp(const LoudLinesApp());
}

/// The root widget, which holds app-wide settings such as the title.
class LoudLinesApp extends StatelessWidget {
  const LoudLinesApp({super.key});

  /// Builds the app shell with the empty board as its only screen.
  @override
  Widget build(BuildContext context) {
    return WidgetsApp(
      title: 'Loud Lines',
      color: const Color(0xFF000000),
      debugShowCheckedModeBanner: false,
      // WidgetsApp needs a route builder; we only have one screen for now.
      pageRouteBuilder: <T>(RouteSettings settings, WidgetBuilder builder) =>
          PageRouteBuilder<T>(
            settings: settings,
            pageBuilder: (context, _, _) => builder(context),
          ),
      home: const EmptyBoardScreen(),
    );
  }
}

/// A blank board, as a placeholder until the design direction is chosen in Phase 2.
class EmptyBoardScreen extends StatelessWidget {
  const EmptyBoardScreen({super.key});

  /// Builds a white surface with the app name in the middle.
  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: Color(0xFFFFFFFF),
      child: Center(
        child: Text(
          'Loud Lines',
          key: Key('app-title'),
          style: TextStyle(color: Color(0xFF000000), fontSize: 32),
        ),
      ),
    );
  }
}
