import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/how_to.dart';
import 'package:lexodle/logic.dart' show Mark;
import 'package:lexodle/ui.dart' show MarkTile;
import 'package:lexodle/logo.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _rule = 'guess the word in as many tries as your difficulty allows.';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('how to play opens on the first visit only', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    await appState.load();
    expect(appState.seenHowTo, isFalse);

    await tester.pumpWidget(const LexodleApp());
    await tester.pumpAndSettle();
    expect(find.text(_rule), findsOneWidget); // opened by itself
    expect(find.byType(LexodleLogo), findsNothing); // on top of the home screen

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(LexodleLogo), findsOneWidget);
    expect(find.text(_rule), findsNothing);

    // a second visit (a fresh app reading the saved flag) stays on the menu
    await tester.pumpWidget(const SizedBox());
    await appState.load();
    expect(appState.seenHowTo, isTrue);
    await tester.pumpWidget(const LexodleApp());
    await tester.pumpAndSettle();
    expect(find.text(_rule), findsNothing);

    // ...and the footer link opens it on demand
    await tester.tap(find.text('how to play'));
    await tester.pumpAndSettle();
    expect(find.text(_rule), findsOneWidget);
  });

  testWidgets('one example shows the three colours, all tiles coloured', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: HowToPage()));
    await tester.pump();
    expect(
      find.textContaining(
        'in the word and in the correct spot',
        findRichText: true,
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('wrong spot', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining('not in the word in any spot', findRichText: true),
      findsOneWidget,
    );
    // the five tiles of the example are all submitted: none is an empty box
    final row = find.byKey(const ValueKey('colours-row'));
    final tiles = tester.widgetList<MarkTile>(
      find.descendant(of: row, matching: find.byType(MarkTile)),
    );
    expect(tiles.length, 5);
    expect(tiles.every((t) => t.mark != null), isTrue);
    expect(tiles.map((t) => t.mark).toSet(), {
      Mark.correct,
      Mark.present,
      Mark.absent,
    });
  });

  testWidgets('the first-visit screen starts a default english game', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    await appState.load();
    // somebody else's choices must not leak into the default game
    appState.setup(lang: 'fr', length: 7, tries: 3, mode: GameMode.quartet);
    await tester.pumpWidget(const LexodleApp());
    await tester.pumpAndSettle();
    expect(find.text(_rule), findsOneWidget); // onboarding, opened by itself
    expect(find.text('start playing'), findsOneWidget);

    await tester.tap(find.text('start playing'));
    await tester.pumpAndSettle();
    // the word file is read with real file IO, which fake-async cannot await
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 2)));
    await tester.pumpAndSettle();
    expect(appState.lang, 'en');
    expect(appState.length, 5);
    expect(appState.tries, 6);
    expect(appState.draw, Draw.sigmoid);
    expect(appState.mode, GameMode.classic);
    expect(find.text('6 tries left'), findsOneWidget);
    expect(find.byKey(const ValueKey('game-title')), findsOneWidget);
    expect(find.textContaining('5 letters · 6 tries'), findsOneWidget);
    expect(find.text(_rule), findsNothing, reason: 'the page is replaced');

    // back from the game is the menu, not the how-to page again
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(LexodleLogo), findsOneWidget);
    expect(find.text(_rule), findsNothing);
  });

  testWidgets('opened later, it is a reference page with no start button', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    await appState.load();
    await tester.pumpWidget(const LexodleApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('how to play'));
    await tester.pumpAndSettle();
    expect(find.text(_rule), findsOneWidget);
    expect(find.text('start playing'), findsNothing);

    // nor does opening it by address
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const LexodleApp(initialRoute: '/how-to'));
    await tester.pumpAndSettle();
    expect(find.text(_rule), findsOneWidget);
    expect(find.text('start playing'), findsNothing);
  });

  testWidgets('one live example covers blanks, the cursor and locks', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: HowToPage()));
    await tester.pump();
    expect(find.text('blanks, the cursor and locks'), findsOneWidget);
    expect(find.textContaining('press space (or _)'), findsOneWidget);
    expect(find.byKey(const ValueKey('try-lock-note')), findsOneWidget);
    // the row has a blank in it, shown as an underscore, and the cursor on it
    expect(find.text('_'), findsOneWidget);
    String status() =>
        tester.widget<Text>(find.byKey(const ValueKey('try-status'))).data!;
    expect(status(), 'cursor on tile 2');
    // a tap moves the cursor
    await tester.tap(find.byKey(const ValueKey('try-3')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(status(), 'cursor on tile 4');
    // a double tap locks the letter, and again unlocks it
    await tester.tap(find.byKey(const ValueKey('try-0')));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(const ValueKey('try-0')));
    await tester.pump();
    expect(status(), 'cursor on tile 1 · locked: 1');
    expect(find.byKey(const ValueKey('locked')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.byKey(const ValueKey('try-0')));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(const ValueKey('try-0')));
    await tester.pump();
    expect(find.byKey(const ValueKey('locked')), findsNothing);
    // a locked letter is where the cursor can still go: it is a tap away
    await tester.tap(find.byKey(const ValueKey('try-0')));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(const ValueKey('try-0')));
    await tester.pump();
    expect(find.byKey(const ValueKey('locked')), findsOneWidget);
    // start again
    await tester.tap(find.byKey(const ValueKey('try-reset')));
    await tester.pump();
    expect(status(), 'cursor on tile 2');
    expect(find.byKey(const ValueKey('locked')), findsNothing);
  });

  testWidgets('the maths is one line, then one line each, then a link', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: HowToPage()));
    await tester.pump();
    expect(find.text('every guess gains bits of information'), findsOneWidget);
    for (final line in [
      'is the bits a guess was expected to gain, against the best guess.',
      'is whether the clues gained more or less than usual.',
      'is how much you gambled on a rare big gain.',
    ]) {
      expect(find.textContaining(line, findRichText: true), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('wiki-skillLuckRisk')), findsOneWidget);
    expect(find.byKey(const ValueKey('wiki-howToPlay')), findsOneWidget);
  });

  testWidgets('one section covers hints, lex, the timer and streaks', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.35)),
          child: child!,
        ),
        home: const HowToPage(),
      ),
    );
    await tester.pump();
    expect(find.text('hints, the timer and streaks'), findsOneWidget);
    for (final line in [
      'hints open after your first game.',
      'lex pays for hints.',
      'timer runs from your first letter',
      'streak counts the days in a row',
    ]) {
      expect(find.textContaining(line, findRichText: true), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('the page is short: no setup, solver or achievements essay', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    await tester.pumpWidget(const MaterialApp(home: HowToPage()));
    await tester.pump();
    expect(find.text('setup'), findsNothing);
    expect(find.text('solver'), findsNothing);
    expect(find.text('achievements'), findsNothing);
    // every line of explanation is short enough for two lines on a phone
    for (final w in tester.widgetList<Text>(find.byType(Text))) {
      final t = w.data ?? w.textSpan?.toPlainText() ?? '';
      expect(t.length, lessThanOrEqualTo(150), reason: t);
    }
  });
}
