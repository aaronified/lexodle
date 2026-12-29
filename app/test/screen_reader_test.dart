import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/game_header.dart';
import 'package:lexodle/guess_input.dart';
import 'package:lexodle/help.dart';
import 'package:lexodle/keyboard.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/multi_game.dart';
import 'package:lexodle/spoken.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const g = Mark.correct, y = Mark.present, x = Mark.absent;
  const english = Language('en', 'English', 'English', [5], {}, 'svg:gb+us');

  setUpAll(loadAppFonts);
  setUp(
    () => SharedPreferences.setMockInitialValues({
      'seenHowTo': true,
      'dailyIntroSeen': true,
    }),
  );

  group('what is said (#343)', () {
    test('a guess, with what each colour means', () {
      expect(
        guessRowLabel(1, 'after', [g, x, y, x, x]),
        'guess 1, after: a right place, f not in, t wrong place, '
        'e not in, r not in',
      );
    });

    test('a guess of one board of several, and of a blind game', () {
      expect(
        guessRowLabel(2, 'ab', [g, x], board: 'board 3'),
        'board 3, guess 2, ab: a right place, b not in',
      );
      expect(
        guessRowLabel(1, 'ab', [null, x], counts: (1, 0)),
        'guess 1, ab: a, b not in; 1 right place, 0 wrong place',
      );
    });

    test('the row being typed, with its blank and its cursor', () {
      final input = GuessInput(5);
      expect(typedRowLabel(input), 'typing: nothing yet; cursor on 1');
      const letters = {'a', 'b', 'u', 't', 'o'};
      for (final ch in ['a', 'b', '_', 'u', 't']) {
        input.type(ch, letters);
      }
      expect(typedRowLabel(input), 'typing: a, b, blank, u, t; cursor on 3');
      input.type('o', letters);
      expect(typedRowLabel(input), 'typing: a, b, o, u, t');
    });

    test('a key', () {
      expect(keyLabel('q'), 'q');
      expect(keyLabel('e', mark: x), 'e, not in the word');
      expect(keyLabel('a', mark: g), 'a, right place');
      expect(
        keyLabel('t', boards: [y, null, x, null]),
        't, board 1 wrong place, board 3 not in the word',
      );
    });

    test('a title', () {
      expect(
        spokenTitle(english, GameMode.classic, 'sat 24 oct', daily: true),
        'english, classic, daily sat 24 oct',
      );
      expect(
        spokenTitle(english, GameMode.classic, '5 letters · 6 tries'),
        'english, classic, 5 letters, 6 tries',
      );
      expect(
        spokenTitle(english, GameMode.equations, '8 tiles · 6 tries'),
        'equations, 8 tiles, 6 tries',
      );
    });
  });

  Future<WordBank> bank(WidgetTester tester) async => (await tester.runAsync(
    () async => WordBank.load(
      (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
    ),
  ))!;

  Future<void> type(WidgetTester tester, String word) async {
    for (final ch in word.split('')) {
      final key = ch == ' '
          ? LogicalKeyboardKey.space
          : LogicalKeyboardKey(ch.codeUnitAt(0));
      await tester.sendKeyEvent(key, character: ch);
    }
    await tester.pump();
  }

  testWidgets('the game screen: a node for each row, key and the title', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.binding.setSurfaceSize(const Size(412, 880));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final b = await bank(tester);
    await appState.load();
    appState.setup(lang: 'en', length: 5, mode: GameMode.classic);
    await tester.pumpWidget(
      MaterialApp(
        home: GamePage(bank: b, daily: const Daily('2026-10-24', 'about')),
      ),
    );
    await tester.pump();
    await type(tester, 'after');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await type(tester, 'ab ut');

    expect(
      find.bySemanticsLabel(
        'guess 1, after: a right place, f not in, t wrong place, '
        'e not in, r not in',
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('typing: a, b, blank, u, t; cursor on 3'),
      findsOneWidget,
    );
    // the tiles are not read one by one: the only "a" is not a tile
    expect(find.bySemanticsLabel('a'), findsNothing);
    expect(
      tester.getSemantics(
        find.bySemanticsLabel('english, classic, daily sat 24 oct'),
      ),
      isSemantics(isHeader: true),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('5 tries left')),
      isSemantics(isLiveRegion: true),
    );
    for (final l in [
      'q',
      'a, right place',
      't, wrong place',
      'e, not in the word',
      'enter',
      'delete',
      'blank',
    ]) {
      expect(
        tester.getSemantics(find.bySemanticsLabel(l)),
        isSemantics(isButton: true, hasTapAction: true, label: l),
        reason: l,
      );
    }
    // a reader's press types
    tester.semantics.tap(find.semantics.byLabel('delete'));
    await tester.pump();
    expect(
      find.bySemanticsLabel('typing: a, b, empty, u, t; cursor on 3'),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('a quartet names the board of a row', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await appState.load();
    appState.setup(lang: 'en', length: 5, mode: GameMode.quartet);
    final b = await bank(tester);
    await tester.pumpWidget(MaterialApp(home: MultiGamePage(bank: b)));
    await tester.pump();
    await type(tester, 'after');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    for (var i = 1; i <= 4; i++) {
      expect(
        find.bySemanticsLabel(RegExp('^board $i, guess 1, after: a ')),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('board $i, typing: nothing yet; cursor on 1'),
        findsOneWidget,
      );
    }
    handle.dispose();
  });

  testWidgets('a disabled enter key is said to be disabled', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LetterKeyboard(
            letters: const {'a', 'b'},
            onLetter: (_) {},
            onEnter: () {},
            onBack: () {},
            enterEnabled: false,
          ),
        ),
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('enter')),
      isSemantics(isButton: true, hasEnabledState: true, isEnabled: false),
    );
    handle.dispose();
  });

  group('the header at 360 by 640 (#300)', () {
    for (final text in [
      '5 letters · 6 tries',
      'wed 24 dec',
      '5 letters · no limit',
    ]) {
      testWidgets('"$text", the back button and "rules" fit', (tester) async {
        final handle = tester.ensureSemantics();
        // the view, so that the screen's width is known to the title
        tester.view
          ..physicalSize = const Size(360, 640)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(Brightness.dark),
            home: const SizedBox(),
          ),
        );
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .push(
              MaterialPageRoute<void>(
                builder: (context) => Scaffold(
                  appBar: AppBar(
                    centerTitle: true,
                    actions: const [ModeHelpButton(mode: GameMode.classic)],
                    title: gameTitle(
                      context,
                      language: english,
                      mode: GameMode.classic,
                      text: text,
                    ),
                  ),
                ),
              ),
            );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final title = find.byKey(const ValueKey('game-title'));
        // whole, on two lines where it must, and still in the middle of the bar
        expect(
          tester
              .renderObject<RenderParagraph>(
                find.descendant(of: title, matching: find.byType(RichText)),
              )
              .didExceedMaxLines,
          isFalse,
        );
        final row = tester.getRect(
          find.ancestor(of: title, matching: find.byType(Row)).first,
        );
        expect(row.center.dx, closeTo(180, .5));
        final rules = find.byKey(const ValueKey('help-button'));
        expect(tester.getSize(rules).height, 48);
        // a 48 dp square around the icon (issue #426)
        expect(tester.getSize(rules).width, 48);
        expect(row.right, lessThan(tester.getRect(rules).left));
        // icon only: the word is spoken, not shown (issue #426)
        expect(find.text('rules'), findsNothing);
        expect(
          tester.getSemantics(find.bySemanticsLabel('rules')),
          isSemantics(isButton: true, tooltip: 'how to play'),
        );
        handle.dispose();
      });
    }
  });

  testWidgets('the share button of a finished game keeps its word (#426)', (
    tester,
  ) async {
    var shared = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(child: HeaderShareButton(onTap: () => shared++)),
        ),
      ),
    );
    expect(find.text('share'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('header-share')));
    expect(shared, 1);
  });
}
