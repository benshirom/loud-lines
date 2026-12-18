// Tests for the text panel and the photo panel: behavior, layout in both languages, touch size.
// Owns a small harness that puts a panel at the bottom of a paper board, as the board does.
// Run with: flutter test test/panels_test.dart

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:loudlines/design/components.dart';
import 'package:loudlines/design/tokens.dart';
import 'package:loudlines/l10n/strings.dart';
import 'package:loudlines/l10n/strings_panels.dart';
import 'package:loudlines/platform/photo_picker.dart';
import 'package:loudlines/screens/photo_panel.dart';
import 'package:loudlines/screens/text_panel.dart';

const List<Size> sizes = <Size>[
  Size(412, 915),
  Size(320, 640),
  Size(1280, 800),
  Size(360, 420),
];

/// Pumps [panel] at the bottom of a paper-colored stack.
Future<void> pumpPanel(
  WidgetTester tester,
  Widget panel,
  AppLanguage language, {
  Size size = const Size(412, 915),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    WidgetsApp(
      color: Ink.black,
      debugShowCheckedModeBanner: false,
      locale: language.locale,
      supportedLocales: <Locale>[for (final l in AppLanguage.values) l.locale],
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppWidgetsLocalizations.delegate,
      ],
      builder: (context, _) => StringsScope(
        strings: language == AppLanguage.he ? Strings.he : Strings.en,
        child: Directionality(
          textDirection: language.direction,
          child: DefaultTextStyle(
            style: const TextStyle(color: Ink.black),
            child: ColoredBox(
              color: Ink.paper,
              child: Stack(
                children: <Widget>[
                  Align(alignment: Alignment.bottomCenter, child: panel),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

PickedPhoto get fakePhoto => PickedPhoto(Uint8List.fromList(<int>[1, 2]), 8, 6);

const en = Strings.en;

void main() {
  group('TextPanel', () {
    Widget panel({
      void Function(String, double)? onDone,
      VoidCallback? onCancel,
    }) => TextPanel(
      color: Ink.red,
      onDone: onDone ?? (_, _) {},
      onCancel: onCancel ?? () {},
    );

    testWidgets('put gives trimmed text and the small size', (tester) async {
      String? text;
      double? size;
      await pumpPanel(
        tester,
        panel(
          onDone: (t, s) {
            text = t;
            size = s;
          },
        ),
        AppLanguage.en,
      );
      await tester.enterText(find.byType(EditableText), '  Hello  ');
      await tester.pump();
      await tester.tap(find.text(en.textPut));
      expect(text, 'Hello');
      expect(size, 0.05);
    });

    testWidgets('Large gives size 0.1', (tester) async {
      double? size;
      await pumpPanel(
        tester,
        panel(onDone: (_, s) => size = s),
        AppLanguage.en,
      );
      await tester.enterText(find.byType(EditableText), 'Hi');
      await tester.tap(find.text(en.textLarge));
      await tester.pump();
      await tester.tap(find.text(en.textPut));
      expect(size, 0.1);
    });

    testWidgets('empty text shows the hint and calls nothing', (tester) async {
      var done = 0;
      await pumpPanel(tester, panel(onDone: (_, _) => done++), AppLanguage.en);
      await tester.enterText(find.byType(EditableText), '   ');
      await tester.tap(find.text(en.textPut));
      await tester.pump();
      expect(done, 0);
      expect(find.text(en.textEmptyHint), findsOneWidget);
    });

    testWidgets('cancel button and Escape call onCancel', (tester) async {
      var cancelled = 0;
      await pumpPanel(
        tester,
        panel(onCancel: () => cancelled++),
        AppLanguage.en,
      );
      await tester.tap(find.text(en.panelCancel));
      expect(cancelled, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      expect(cancelled, 2);
    });
  });

  group('PhotoPanel', () {
    Widget panel({
      PickPhoto? pick,
      Future<String?> Function(PickedPhoto)? onPicked,
      bool camera = true,
    }) => PhotoPanel(
      camera: camera,
      pick: pick ?? (_) async => null,
      onPicked: onPicked ?? (_) async => null,
      onCancel: () {},
    );

    testWidgets('camera button is hidden when there is no camera', (
      tester,
    ) async {
      await pumpPanel(tester, panel(camera: false), AppLanguage.en);
      expect(find.text(en.photoTake), findsNothing);
      expect(find.text(en.photoPick), findsOneWidget);
    });

    testWidgets('a picked photo goes to onPicked', (tester) async {
      PickedPhoto? got;
      PhotoSource? source;
      await pumpPanel(
        tester,
        panel(
          pick: (s) async {
            source = s;
            return fakePhoto;
          },
          onPicked: (p) async {
            got = p;
            return null;
          },
        ),
        AppLanguage.en,
      );
      await tester.tap(find.text(en.photoTake));
      await tester.pump();
      expect(got?.width, 8);
      expect(source, PhotoSource.camera);
    });

    testWidgets('the busy text shows while onPicked runs', (tester) async {
      final done = Completer<String?>();
      await pumpPanel(
        tester,
        panel(pick: (_) async => fakePhoto, onPicked: (_) => done.future),
        AppLanguage.en,
      );
      await tester.tap(find.text(en.photoPick));
      await tester.pump();
      expect(find.text(en.photoPutting), findsOneWidget);
      done.complete(null);
      await tester.pump();
    });

    testWidgets('an error text from onPicked is shown', (tester) async {
      await pumpPanel(
        tester,
        panel(pick: (_) async => fakePhoto, onPicked: (_) async => 'Too big'),
        AppLanguage.en,
      );
      await tester.tap(find.text(en.photoPick));
      await tester.pump();
      expect(find.text('Too big'), findsOneWidget);
      expect(find.text(en.photoPick), findsOneWidget);
    });

    testWidgets('cancel in the picker keeps the panel', (tester) async {
      var picked = 0;
      await pumpPanel(
        tester,
        panel(
          pick: (_) async => null,
          onPicked: (_) async {
            picked++;
            return null;
          },
        ),
        AppLanguage.en,
      );
      await tester.tap(find.text(en.photoPick));
      await tester.pump();
      expect(picked, 0);
      expect(find.text(en.photoPick), findsOneWidget);
    });

    testWidgets('a throwing picker shows the could-not-open text', (
      tester,
    ) async {
      await pumpPanel(
        tester,
        panel(pick: (_) async => throw Exception('no')),
        AppLanguage.en,
      );
      await tester.tap(find.text(en.photoPick));
      await tester.pump();
      expect(find.text(en.photoOpenFailed), findsOneWidget);
    });
  });

  group('layout and accessibility', () {
    final panels = <String, Widget Function()>{
      'text': () =>
          TextPanel(color: Ink.red, onDone: (_, _) {}, onCancel: () {}),
      'photo': () => PhotoPanel(
        camera: true,
        pick: (_) async => null,
        onPicked: (_) async => null,
        onCancel: () {},
      ),
      'photo error': () => PhotoPanel(
        camera: true,
        pick: (_) async => fakePhoto,
        onPicked: (_) async => 'Too big',
        onCancel: () {},
      ),
    };

    for (final language in AppLanguage.values) {
      for (final entry in panels.entries) {
        for (final size in sizes) {
          testWidgets('${entry.key} ${language.name} $size', (tester) async {
            await pumpPanel(tester, entry.value(), language, size: size);
            expect(tester.takeException(), isNull);
          });
        }
        for (final scale in <double>[1.3, 2.0]) {
          for (final size in sizes.take(2)) {
            testWidgets('${entry.key} ${language.name} scale $scale $size', (
              tester,
            ) async {
              await pumpPanel(
                tester,
                entry.value(),
                language,
                size: size,
                textScale: scale,
              );
              expect(tester.takeException(), isNull);
            });
          }
        }
        testWidgets('${entry.key} ${language.name} guidelines', (tester) async {
          final handle = tester.ensureSemantics();
          await pumpPanel(tester, entry.value(), language);
          if (entry.key == 'photo error') {
            await tester.tap(find.byType(Pressable).first);
            await tester.pump();
          }
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          handle.dispose();
        });
      }
    }
  });
}
