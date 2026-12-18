// Tests for the board list screen: rows, plan line, new board panel, keep editable, offline,
// layout at several sizes and text scales, touch size, labels and contrast.
// Run with: flutter test test/board_list_screen_test.dart

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:loudlines/design/tokens.dart';
import 'package:loudlines/l10n/strings.dart';
import 'package:loudlines/screens/board_list_screen.dart';
import 'package:loudlines/sync/board_directory.dart';
import 'package:loudlines/sync/demo_board_directory.dart';

const List<Size> sizes = <Size>[
  Size(412, 915),
  Size(320, 640),
  Size(1280, 800),
  Size(360, 420),
];

const BoardSummary ownBoard = BoardSummary(
  id: 'a',
  name: 'Our board',
  kind: 'couple',
  isOwner: true,
  memberCount: 2,
  memberLimit: 2,
  writable: true,
);

const BoardSummary oldBoard = BoardSummary(
  id: 'b',
  name: 'Old board',
  kind: 'couple',
  isOwner: true,
  memberCount: 1,
  memberLimit: 2,
  writable: false,
);

const PlanInfo fullPlan = PlanInfo(
  name: 'couple',
  totalCap: 2,
  kinds: <String, KindLimit>{'couple': KindLimit(maxBoards: 2, maxMembers: 2)},
  ownedByKind: <String, int>{'couple': 2},
);

const PlanInfo roomPlan = PlanInfo(
  name: 'couple',
  totalCap: 3,
  kinds: <String, KindLimit>{'couple': KindLimit(maxBoards: 3, maxMembers: 2)},
  ownedByKind: <String, int>{'couple': 2},
);

const PlanInfo twoKindsPlan = PlanInfo(
  name: 'couple_and_friends',
  totalCap: 5,
  kinds: <String, KindLimit>{
    'couple': KindLimit(maxBoards: 3, maxMembers: 2),
    'group': KindLimit(maxBoards: 2, maxMembers: 6),
  },
  ownedByKind: <String, int>{'couple': 2},
);

/// Pumps the screen at one size, language and text scale.
Future<void> pumpList(
  WidgetTester tester,
  DemoBoardDirectory directory, {
  AppLanguage language = AppLanguage.en,
  Size size = const Size(412, 915),
  double textScale = 1,
  void Function(BoardSummary)? onOpen,
  VoidCallback? onJoin,
  String? openBoardId,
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
            child: BoardListScreen(
              directory: directory,
              onOpen: onOpen ?? (_) {},
              onJoin: onJoin ?? () {},
              openBoardId: openBoardId,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

DemoBoardDirectory twoBoards([PlanInfo plan = fullPlan]) =>
    DemoBoardDirectory(boards: <BoardSummary>[ownBoard, oldBoard], plan: plan);

void main() {
  group('behavior', () {
    testWidgets('shows names, plan line, view-only tag and open-now mark', (
      tester,
    ) async {
      await pumpList(tester, twoBoards(), openBoardId: 'a');
      expect(find.text('Our board'), findsOneWidget);
      expect(find.text('Old board'), findsOneWidget);
      expect(find.text('2 of 2 boards on your plan'), findsOneWidget);
      expect(find.text('View only'), findsOneWidget);
      expect(find.text('Open now'), findsOneWidget);
    });

    testWidgets('plan line for one board', (tester) async {
      await pumpList(tester, DemoBoardDirectory());
      expect(find.text('1 of 1 board on your plan'), findsOneWidget);
    });

    testWidgets('tap on a row calls onOpen with that board', (tester) async {
      BoardSummary? opened;
      await pumpList(tester, twoBoards(), onOpen: (b) => opened = b);
      await tester.tap(find.text('Old board'));
      await tester.pump();
      expect(opened?.id, 'b');
    });

    testWidgets('full plan hides New board and explains', (tester) async {
      await pumpList(tester, twoBoards());
      expect(find.text('New board'), findsNothing);
      expect(find.textContaining('Your plan has room for 2 boards'), findsOne);
    });

    testWidgets('empty list shows the sign and both actions', (tester) async {
      final directory = DemoBoardDirectory(
        boards: <BoardSummary>[],
        plan: const PlanInfo(
          name: 'couple',
          totalCap: 1,
          kinds: <String, KindLimit>{
            'couple': KindLimit(maxBoards: 1, maxMembers: 2),
          },
          ownedByKind: <String, int>{},
        ),
      );
      var joined = false;
      await pumpList(tester, directory, onJoin: () => joined = true);
      expect(find.text('No boards yet'), findsOneWidget);
      expect(find.text('New board'), findsOneWidget);
      await tester.tap(find.text('I have a code'));
      expect(joined, isTrue);
    });

    testWidgets('make a board: opens it with the new id', (tester) async {
      final directory = twoBoards(roomPlan);
      BoardSummary? opened;
      await pumpList(tester, directory, onOpen: (b) => opened = b);
      await tester.tap(find.text('New board'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), 'Trip');
      await tester.tap(find.text('Make the board'));
      await tester.pumpAndSettle();
      expect(directory.calls, contains('createBoard Trip couple'));
      expect(opened?.id, 'demo-3');
      expect(opened?.name, 'Trip');
      expect(opened?.isOwner, isTrue);
    });

    testWidgets('empty name shows the hint and makes no call', (tester) async {
      final directory = twoBoards(roomPlan);
      await pumpList(tester, directory);
      await tester.tap(find.text('New board'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), '   ');
      await tester.tap(find.text('Make the board'));
      await tester.pumpAndSettle();
      expect(find.text('Give the board a name'), findsOneWidget);
      expect(directory.calls.any((c) => c.startsWith('createBoard')), isFalse);
    });

    testWidgets('two kinds show the choice; group makes a group board', (
      tester,
    ) async {
      final directory = twoBoards(twoKindsPlan);
      await pumpList(tester, directory);
      await tester.tap(find.text('New board'));
      await tester.pumpAndSettle();
      expect(find.text('Two people'), findsOneWidget);
      await tester.tap(find.text('Small group (up to 6)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Make the board'));
      await tester.pumpAndSettle();
      expect(directory.calls.last, startsWith('createBoard'));
      expect(directory.calls.last, endsWith(' group'));
    });

    testWidgets('one kind shows no choice', (tester) async {
      await pumpList(tester, twoBoards(roomPlan));
      await tester.tap(find.text('New board'));
      await tester.pumpAndSettle();
      expect(find.text('Two people'), findsNothing);
    });

    testWidgets('a refusal shows the no-room text', (tester) async {
      final directory = twoBoards(roomPlan);
      await pumpList(tester, directory);
      await tester.tap(find.text('New board'));
      await tester.pumpAndSettle();
      directory.refuseWith = 'plan_limit_total';
      await tester.tap(find.text('Make the board'));
      await tester.pumpAndSettle();
      expect(
        find.text('Your plan has no room for another board of this kind'),
        findsOneWidget,
      );
    });

    testWidgets('keep editable only on owned view-only boards, then reloads', (
      tester,
    ) async {
      final directory = twoBoards();
      await pumpList(tester, directory);
      expect(find.text('Keep this one editable'), findsOneWidget);
      final before = directory.calls.where((c) => c == 'myBoards').length;
      await tester.tap(find.text('Keep this one editable'));
      await tester.pumpAndSettle();
      expect(directory.calls, contains('pickEditable b'));
      expect(
        directory.calls.where((c) => c == 'myBoards').length,
        greaterThan(before),
      );
    });

    testWidgets('no keep button when the view-only board is not mine', (
      tester,
    ) async {
      const theirs = BoardSummary(
        id: 'c',
        name: 'Theirs',
        kind: 'couple',
        isOwner: false,
        memberCount: 2,
        memberLimit: 2,
        writable: false,
      );
      await pumpList(
        tester,
        DemoBoardDirectory(boards: <BoardSummary>[theirs], plan: fullPlan),
      );
      expect(find.text('Keep this one editable'), findsNothing);
    });

    testWidgets('offline shows the connection text; retry works', (
      tester,
    ) async {
      final directory = twoBoards()..offline = true;
      await pumpList(tester, directory);
      expect(find.text('This needs a connection'), findsOneWidget);
      directory.offline = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Our board'), findsOneWidget);
      expect(find.text('This needs a connection'), findsNothing);
    });

    testWidgets('Hebrew texts show', (tester) async {
      await pumpList(tester, twoBoards(), language: AppLanguage.he);
      expect(find.text('הלוחות שלי'), findsOneWidget);
      expect(find.text('2 מתוך 2 לוחות בתוכנית שלך'), findsOneWidget);
      expect(find.text('צפייה בלבד'), findsOneWidget);
    });
  });

  group('RTL-1 and A11Y-1', () {
    /// The states each screen is checked in.
    final Map<String, DemoBoardDirectory Function()> states =
        <String, DemoBoardDirectory Function()>{
          'loaded': twoBoards,
          'room': () => twoBoards(twoKindsPlan),
          'empty': () =>
              DemoBoardDirectory(boards: <BoardSummary>[], plan: roomPlan),
        };

    for (final language in AppLanguage.values) {
      for (final state in states.entries) {
        for (final size in sizes) {
          testWidgets(
            '${state.key} ${language.name} ${size.width}x${size.height} lays out',
            (tester) async {
              await pumpList(
                tester,
                state.value(),
                language: language,
                size: size,
              );
              expect(tester.takeException(), isNull);
            },
          );
        }
        for (final scale in <double>[1.3, 2.0]) {
          testWidgets(
            '${state.key} ${language.name}: text scale $scale lays out',
            (tester) async {
              await pumpList(
                tester,
                state.value(),
                language: language,
                textScale: scale,
              );
              expect(tester.takeException(), isNull);
              await pumpList(
                tester,
                state.value(),
                language: language,
                size: const Size(320, 640),
                textScale: scale,
              );
              expect(tester.takeException(), isNull);
            },
          );
        }
      }

      testWidgets('panel open ${language.name} lays out and meets guidelines', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await pumpList(tester, twoBoards(twoKindsPlan), language: language);
        final newBoard = language == AppLanguage.he ? 'לוח חדש' : 'New board';
        await tester.tap(find.text(newBoard));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        handle.dispose();
      });

      testWidgets('${language.name}: touch size, labels, contrast', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await pumpList(tester, twoBoards(), language: language);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        handle.dispose();
      });
    }
  });
}
