// Tests for the enabled flag of ToolButton: no tap, faded icon, announced as disabled.
// Owns small widget tests only. Run with: flutter test test/tool_button_test.dart

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:loudlines/design/components.dart';
import 'package:loudlines/design/icons.dart';
import 'package:loudlines/design/tokens.dart';

Widget _harness(Widget child) => Directionality(
  textDirection: TextDirection.ltr,
  child: Center(child: child),
);

void main() {
  testWidgets('enabled by default: tap works and semantics are enabled', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(
      _harness(
        ToolButton(icon: SignIcon.undo, label: 'Undo', onTap: () => taps++),
      ),
    );
    await tester.tap(find.byType(ToolButton));
    expect(taps, 1);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Undo')),
      isSemantics(hasEnabledState: true, isEnabled: true, hasTapAction: true),
    );
    handle.dispose();
  });

  testWidgets('disabled: no tap, faded, not enabled, still 48 px', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(
      _harness(
        ToolButton(
          icon: SignIcon.undo,
          label: 'Undo',
          enabled: false,
          onTap: () => taps++,
        ),
      ),
    );
    await tester.tap(find.byType(ToolButton));
    expect(taps, 0);
    final opacity = tester.widget<Opacity>(
      find.descendant(
        of: find.byType(ToolButton),
        matching: find.byType(Opacity),
      ),
    );
    expect(opacity.opacity, lessThan(1));
    expect(
      tester.getSemantics(find.bySemanticsLabel('Undo')),
      isSemantics(hasEnabledState: true, isEnabled: false),
    );
    final size = tester.getSize(find.byType(Pressable));
    expect(size.width, greaterThanOrEqualTo(Sizes.touch));
    expect(size.height, greaterThanOrEqualTo(Sizes.touch));
    handle.dispose();
  });
}
