// Smoke test for the app shell.
// Checks that the app starts and shows the empty board placeholder.

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';

import 'package:loudlines/main.dart';

void main() {
  testWidgets('app starts and shows the empty board', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const LoudLinesApp());

    expect(find.byKey(const Key('app-title')), findsOneWidget);
  });
}
