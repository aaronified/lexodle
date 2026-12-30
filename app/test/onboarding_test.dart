import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/backup.dart';
import 'package:lexodle/first_run/lex_step_page.dart';
import 'package:lexodle/ladder.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/my_dailies.dart';
import 'package:lexodle/today_page.dart';
import 'package:lexodle/ui.dart' show radiusContainer;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> fresh([Map<String, Object> prefs = const {}]) async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true, ...prefs});
    await appState.load();
    appState.setup(lang: 'en', mode: GameMode.classic);
    appState.stats.played = 0;
    appState.lex.veteran = false;
    appState.myDailies = MyDailies();
    appState.introCardsDone.clear();
    appState.modesTaught.clear();
  }

  group('the skip path (#253)', () {
    test('the ladder lines come from the ladder', () {
      expect(skipLadderLines('en', 0), [
        (1, 'lex, hints'),
        (3, 'achievements'),
        (4, 'quartet, choose dailies, learn tab'),
        (9, 'my words, words tab'),
        (22, 'all 11 modes'),
      ]);
      // only what is still ahead
      expect(skipLadderLines('en', 4).first, (9, 'my words, words tab'));
      expect(skipLadderLines('en', 22), isEmpty);
      // no geography outside english: the last mode is mastermind
      expect(skipLadderLines('es', 0).last, (20, 'all 10 modes'));
    });

    test('show everything opens every step, and is kept', () async {
      await fresh({'skippedFirstRun': true});
      expect(appState.skippedFirstRun, isTrue);
      expect(appState.stepOpen('my words'), isFalse);
      appState.setShowEverything(true);
      expect(appState.stepOpen('my words'), isTrue);
      expect(appState.allModesOpen, isTrue);
      expect(appState.earnedLevel, 0);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('showEverything'), isTrue);
      await appState.load();
      expect(appState.showEverything, isTrue);
      appState.setShowEverything(false);
      expect(appState.stepOpen('my words'), isFalse);
    });

    test('a backup keeps both, and a damaged value is refused', () async {
      await fresh({'skippedFirstRun': true, 'showEverything': true});
      final b = parseBackup(backupToText(appState));
      expect(b.settings['skippedFirstRun'], isTrue);
      expect(b.settings['showEverything'], isTrue);
      final bad = backupToText(appState).replaceFirst(
        RegExp(r'"showEverything":\s*true'),
        '"showEverything":"yes"',
      );
      expect(() => parseBackup(bad), throwsFormatException);
      appState.setShowEverything(false);
    });

    Future<void> show(WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: TodayPage())),
      );
      await tester.pump();
    }

    final card = find.byKey(const ValueKey('today-skip-card'));

    testWidgets('no card without the skip', (tester) async {
      await fresh();
      await show(tester);
      expect(card, findsNothing);
    });

    testWidgets('the card lists the steps; the switch opens everything', (
      tester,
    ) async {
      await fresh({'skippedFirstRun': true});
      addTearDown(() => appState.setShowEverything(false));
      await show(tester);
      expect(card, findsOneWidget);
      // the corner of every card and group on today (issue #295)
      expect(
        (tester.widget<Container>(card).decoration! as BoxDecoration)
            .borderRadius,
        BorderRadius.circular(radiusContainer),
      );
      expect(find.text('more opens as you play'), findsOneWidget);
      expect(find.text('1 game'), findsOneWidget);
      expect(find.text('all 11 modes'), findsOneWidget);
      // nothing has opened yet, so no step card
      expect(
        find.byKey(const ValueKey('today-new-achievements')),
        findsNothing,
      );
      await tester.tap(find.byKey(const ValueKey('today-show-everything')));
      await tester.pump();
      expect(appState.showEverything, isTrue);
      // the card stays, with its switch on, and the first unlock is announced
      expect(card, findsOneWidget);
      expect(
        find.byKey(const ValueKey('today-new-skill, luck and risk')),
        findsOneWidget,
      );
    });

    testWidgets('the tour finisher sees the same card (issue #415)', (
      tester,
    ) async {
      await fresh();
      addTearDown(() => appState.setShowEverything(false));
      await show(tester);
      expect(card, findsNothing);
      appState.markFirstRunToured();
      await tester.pump();
      await show(tester);
      expect(card, findsOneWidget);
      expect(find.text('more opens as you play'), findsOneWidget);
      expect(find.text('all 11 modes'), findsOneWidget);
      // kept across a restart, and carried by a backup
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('firstRunToured'), isTrue);
      await appState.load();
      expect(appState.firstRunToured, isTrue);
      final b = parseBackup(backupToText(appState));
      expect(b.settings['firstRunToured'], isTrue);
    });

    testWidgets('a veteran never sees it', (tester) async {
      await fresh({'skippedFirstRun': true});
      appState.lex.veteran = true;
      addTearDown(() => appState.lex.veteran = false);
      await show(tester);
      expect(card, findsNothing);
    });
  });

  group('lex and hints (#260)', () {
    test('the lines carry the code\'s numbers', () {
      expect(
        hintPricesLine(),
        ' shows one letter: grey 10, wrong place 25, right place 50 lex. '
        'your first is free.',
      );
      expect(medalPayLines(), [
        'bronze 1 · silver 2 · gold 3 · platinum 5',
        'quartet, blind × 2 · relay race × 1.5',
      ]);
    });

    testWidgets('the maths fold, and okay goes on', (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var okay = 0;
      await tester.pumpWidget(
        MaterialApp(home: LexStepPage(onOkay: () => okay++)),
      );
      expect(find.text('lex and hints'), findsOneWidget);
      expect(find.text('skill'), findsOneWidget);
      expect(find.text('luck'), findsOneWidget);
      expect(find.text('risk'), findsOneWidget);
      final maths = find.byKey(const ValueKey('lex-step-maths'));
      expect(maths, findsNothing);
      await tester.tap(find.byKey(const ValueKey('lex-step-maths-toggle')));
      await tester.pumpAndSettle();
      expect(maths, findsOneWidget);
      expect(find.text('what a medal pays'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('lex-step-okay')));
      await tester.tap(find.byKey(const ValueKey('lex-step-okay')));
      expect(okay, 1);
    });
  });
}
