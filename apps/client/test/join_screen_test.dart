// Tests for the join screen: code format, answers, refusal texts, layout, touch size, labels.
// Owns a small directory that answers join with a chosen status.
// Run with: flutter test test/join_screen_test.dart

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:loudlines/design/tokens.dart';
import 'package:loudlines/l10n/strings.dart';
import 'package:loudlines/screens/join_screen.dart';
import 'package:loudlines/sync/board_directory.dart';
import 'package:loudlines/sync/demo_board_directory.dart';

const List<Size> sizes = <Size>[
  Size(412, 915),
  Size(320, 640),
  Size(1280, 800),
  Size(360, 420),
];

/// A demo directory whose join gives a chosen answer.
class AnswerDirectory extends DemoBoardDirectory {
  AnswerDirectory(this.answer);

  final JoinResult answer;

  @override
  Future<JoinResult> join(String code) async {
    calls.add('join $code');
    await Future<void>.delayed(Duration.zero);
    return answer;
  }
}

/// Pumps the join screen at one size, language and text scale.
Future<void> pumpJoin(
  WidgetTester tester,
  BoardDirectory directory, {
  AppLanguage language = AppLanguage.en,
  Size size = const Size(412, 915),
  double textScale = 1,
  void Function(String)? onJoined,
  String? initialCode,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final strings = language == AppLanguage.he ? Strings.he : Strings.en;
  await tester.pumpWidget(
    WidgetsApp(
      color: Ink.black,
      builder: (context, _) => StringsScope(
        strings: strings,
        child: Directionality(
          textDirection: language.direction,
          child: DefaultTextStyle(
            style: const TextStyle(color: Ink.black),
            child: JoinScreen(
              directory: directory,
              onJoined: onJoined ?? (_) {},
              onClose: () {},
              initialCode: initialCode,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Types [text] and taps the Join button.
Future<void> tryJoin(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(EditableText), text);
  await tester.tap(find.text('Join').last);
  await tester.pumpAndSettle();
}

void main() {
  group('behavior', () {
    testWidgets('bad format shows the text and makes no join call', (
      tester,
    ) async {
      final directory = DemoBoardDirectory();
      await pumpJoin(tester, directory);
      await tryJoin(tester, 'abc');
      expect(
        find.text(
          'This does not look like a code. Check the 8 letters and numbers.',
        ),
        findsOneWidget,
      );
      expect(directory.calls.any((c) => c.startsWith('join')), isFalse);
    });

    testWidgets('valid code calls onJoined with the board id', (tester) async {
      final directory = DemoBoardDirectory();
      String? joined;
      await pumpJoin(tester, directory, onJoined: (id) => joined = id);
      await tryJoin(tester, 'K7Q4M2HX');
      expect(directory.calls, contains('join K7Q4M2HX'));
      expect(joined, 'demo-board');
    });

    testWidgets('lower case works', (tester) async {
      final directory = DemoBoardDirectory();
      String? joined;
      await pumpJoin(tester, directory, onJoined: (id) => joined = id);
      await tryJoin(tester, 'k7q4m2hx');
      expect(joined, 'demo-board');
    });

    testWidgets('a full link works', (tester) async {
      final directory = DemoBoardDirectory();
      String? joined;
      await pumpJoin(tester, directory, onJoined: (id) => joined = id);
      await tryJoin(tester, 'loudlines://join/k7q4m2hx');
      expect(joined, 'demo-board');
    });

    testWidgets('initial code is prefilled', (tester) async {
      await pumpJoin(tester, DemoBoardDirectory(), initialCode: 'K7Q4M2HX');
      expect(find.text('K7Q4M2HX'), findsOneWidget);
    });

    testWidgets('already a member opens the board', (tester) async {
      String? joined;
      await pumpJoin(
        tester,
        AnswerDirectory(const JoinResult(JoinStatus.alreadyMember, 'x')),
        onJoined: (id) => joined = id,
      );
      await tryJoin(tester, 'K7Q4M2HX');
      expect(joined, 'x');
    });

    final refusals = <JoinStatus, String>{
      JoinStatus.badCode: 'This code does not work. It may be wrong, cancelled or older than 7 days. Ask for a new one.',
      JoinStatus.boardFull: 'This board is full.',
      JoinStatus.boardViewOnly:
          'This board is view only right now, so nobody new can join.',
      JoinStatus.tooManyTries: 'Too many tries. Wait 10 minutes and try again.',
    };
    for (final entry in refusals.entries) {
      testWidgets('${entry.key.name} shows its text', (tester) async {
        String? joined;
        await pumpJoin(
          tester,
          AnswerDirectory(JoinResult(entry.key)),
          onJoined: (id) => joined = id,
        );
        await tryJoin(tester, 'K7Q4M2HX');
        expect(find.text(entry.value), findsOneWidget);
        expect(joined, isNull);
      });
    }

    testWidgets('offline shows the connection text', (tester) async {
      final directory = DemoBoardDirectory()..offline = true;
      await pumpJoin(tester, directory);
      await tryJoin(tester, 'K7Q4M2HX');
      expect(find.text('This needs a connection'), findsOneWidget);
    });

    testWidgets('a second tap while waiting makes one call', (tester) async {
      final directory = DemoBoardDirectory();
      await pumpJoin(tester, directory);
      await tester.enterText(find.byType(EditableText), 'K7Q4M2HX');
      await tester.tap(find.text('Join').last);
      await tester.tap(find.text('Join').last);
      await tester.pumpAndSettle();
      expect(directory.calls.where((c) => c.startsWith('join')).length, 1);
    });
  });

  group('RTL-1 and A11Y-1', () {
    for (final language in AppLanguage.values) {
      for (final withError in <bool>[false, true]) {
        final state = withError ? 'error' : 'empty';
        Future<void> show(
          WidgetTester tester, {
          Size size = const Size(412, 915),
          double textScale = 1,
        }) async {
          await pumpJoin(
            tester,
            DemoBoardDirectory(),
            language: language,
            size: size,
            textScale: textScale,
          );
          if (withError) {
            await tester.enterText(find.byType(EditableText), 'abc');
            final join = language == AppLanguage.he ? 'הצטרפות' : 'Join';
            await tester.tap(find.text(join).last);
            await tester.pumpAndSettle();
          }
        }

        for (final size in sizes) {
          testWidgets(
            '$state ${language.name} ${size.width}x${size.height} lays out',
            (tester) async {
              await show(tester, size: size);
              expect(tester.takeException(), isNull);
            },
          );
        }
        for (final scale in <double>[1.3, 2.0]) {
          testWidgets('$state ${language.name}: text scale $scale lays out', (
            tester,
          ) async {
            await show(tester, textScale: scale);
            expect(tester.takeException(), isNull);
            await show(tester, size: const Size(320, 640), textScale: scale);
            expect(tester.takeException(), isNull);
          });
        }
        testWidgets('$state ${language.name}: touch size, labels, contrast', (
          tester,
        ) async {
          final handle = tester.ensureSemantics();
          await show(tester);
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
