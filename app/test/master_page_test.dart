import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/master_game.dart';
import 'package:lexodle/master_page.dart';
import 'package:lexodle/ui.dart' show helperDotColor;
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({'seenHowTo': true}));

  Future<(WordBank, MasterGame)> open(
    WidgetTester tester,
    MasterKind kind,
  ) async {
    final bank = (await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    ))!;
    final game = MasterGame(
      bank: bank,
      kind: kind,
      length: 5,
      answer: 'prism',
      analyse: false,
    );
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: MasterPage(bank: bank, kind: kind, game: game),
      ),
    );
    return (bank, game);
  }

  Future<void> play(WidgetTester tester, MasterGame game, String w) async {
    for (final ch in w.split('')) {
      game.type(ch);
    }
    await tester.pump();
    await tester.runAsync(() => game.submit());
    await tester.pump();
  }

  testWidgets('classic: a guess, the pool, the logic and the word list', (
    tester,
  ) async {
    final (_, game) = await open(tester, MasterKind.classic);
    expect(find.text('guess the hidden word'), findsOneWidget);
    await play(tester, game, 'crane');
    expect(game.rows.length, 1);
    expect(find.textContaining('words fit'), findsOneWidget);
    expect(find.text('likeliest'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('master-logic')));
    await tester.pumpAndSettle();
    expect(find.text('the logic, letter by letter'), findsOneWidget);
    expect(find.textContaining('of the'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('dialog-close')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('master-pool')));
    await tester.pumpAndSettle();
    expect(find.textContaining('words that fit'), findsWidgets);
    expect(find.byKey(const ValueKey('master-all-words')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('dialog-close')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('master-likeliest')));
    await tester.pumpAndSettle();
    expect(find.text('likeliest answers'), findsOneWidget);
    await tester.tap(find.text('use').first);
    await tester.pumpAndSettle();
    expect(game.typed.length, 5);
  });

  testWidgets('the bets for luck are worked out when they are looked at', (
    tester,
  ) async {
    final en = (await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    ))!;
    // (a short list: its analysis is done in a few frames)
    final words = en.answers(5).take(200).toList();
    final bank = WordBank.custom(
      en.language,
      {5: words},
      {5: List.filled(words.length, 1)},
      curveOrigin: WordBank.defaultCurveOrigin,
      curveWidth: WordBank.defaultCurveWidth,
    );
    final game = MasterGame(
      bank: bank,
      kind: MasterKind.classic,
      length: 5,
      answer: words[50],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: MasterPage(bank: bank, kind: MasterKind.classic, game: game),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(game.landscape, isNotNull);
    expect(game.betsForLuck, isNull);
    await tester.tap(find.byKey(const ValueKey('master-luck')));
    await tester.pumpAndSettle();
    expect(game.betsForLuck, hasLength(2));
    for (final w in game.betsForLuck!) {
      expect(find.text(w), findsOneWidget);
    }
    expect(find.text('working out the best guesses…'), findsNothing);
    // the next position has bets of its own
    game.use(words[0]);
    unawaited(game.submit());
    await tester.pump(const Duration(seconds: 1));
    expect(game.pool.length, lessThan(words.length));
    expect(game.betsForLuck, isNull);
  });

  testWidgets('at 360x640 the enter key stays on screen after eight guesses', (
    tester,
  ) async {
    final (bank, game) = await open(tester, MasterKind.classic);
    tester.view.physicalSize = const Size(360, 640);
    await tester.pump();
    for (final w in bank.guessable(5).where((w) => w != 'prism').take(8)) {
      await play(tester, game, w);
    }
    expect(game.rows.length, 8);
    await tester.pumpAndSettle();
    final enter = tester.getRect(find.text('enter'));
    expect(enter.top, greaterThanOrEqualTo(0));
    expect(enter.bottom, lessThanOrEqualTo(640));
  });

  testWidgets('blind: two count tiles, and a tap on a tile does not throw', (
    tester,
  ) async {
    final (_, game) = await open(tester, MasterKind.blind);
    await play(tester, game, 'crane');
    expect(find.byKey(const ValueKey('count-green-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('count-yellow-0')), findsOneWidget);
    await tester.tap(find.text('c').first);
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('master-logic')));
    await tester.pumpAndSettle();
    expect(find.text('the logic, letter by letter'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('blind: every coloured tile has an info dot that says why', (
    tester,
  ) async {
    final (_, game) = await open(tester, MasterKind.blind);
    Finder info(int r, int i) => find.byKey(ValueKey('info-$r-$i'));
    String why() =>
        tester.widget<Text>(find.byKey(const ValueKey('tile-why'))).data!;
    Future<void> close() async {
      await tester.tap(find.byKey(const ValueKey('dialog-close')));
      await tester.pumpAndSettle();
    }

    // vouch has no right letter (the word is prism): five grey tiles the
    // counts set, each with its dot
    await play(tester, game, 'vouch');
    await play(tester, game, 'crane');
    for (var i = 0; i < 5; i++) {
      expect(info(0, i), findsOneWidget);
    }
    // a settled tile's dot is the helper's dot, in its colour
    final settled = tester.widget<Container>(
      find.descendant(of: info(0, 0), matching: find.byType(Container)).last,
    );
    final scheme = Theme.of(tester.element(info(0, 0))).colorScheme;
    expect(
      (settled.decoration! as BoxDecoration).color,
      helperDotColor(scheme),
    );
    // crane: the c is out, the rest is open and has no dot
    expect(info(1, 0), findsOneWidget);
    for (var i = 1; i < 5; i++) {
      expect(game.shownAt(1, i), isNull);
      expect(info(1, i), findsNothing);
    }
    // a tap on the dot opens the reason, and does not change the tile
    await tester.tap(info(0, 0));
    await tester.pumpAndSettle();
    expect(why(), 'grey: guess 1 has no right letter, so v is out.');
    await close();
    expect(game.shownAt(0, 0), Mark.absent);
    // a pencilled tile gets its dot: what the player marked, and how many of
    // the words that fit agree
    // a tap would pass the grey and the yellow by (the first tap is grey, and
    // the counts have no yellow): the pencil is put to green instead
    game.pencil.put(game.rows[1].word, 1, 1, Mark.correct);
    game.notifyListeners(); // ignore: invalid_use_of_protected_member
    await tester.pump();
    expect(game.shownAt(1, 1), Mark.correct);
    expect(info(1, 1), findsOneWidget);
    await tester.tap(info(1, 1));
    await tester.pumpAndSettle();
    expect(why(), startsWith('you marked r as right place. it can be: '));
    expect(why(), contains('words that fit agree'));
    await close();
    expect(game.shownAt(1, 1), Mark.correct);
    // a second green in a guess that has one: red dots, and each names the
    // other
    // (a tap would pass the full green by: the pencil is put there)
    game.pencil.put(game.rows[1].word, 1, 2, Mark.correct);
    game.notifyListeners(); // ignore: invalid_use_of_protected_member
    await tester.pump();
    expect(game.wrongAt(1, 1), isTrue);
    expect(game.wrongAt(1, 2), isTrue);
    await tester.tap(info(1, 2));
    await tester.pumpAndSettle();
    expect(
      why(),
      'you marked a as right place. red dot: it cannot be true together with the '
      'right-place r of guess 2. no string of letters that fits the counts gives '
      'them all.',
    );
    await close();
    // every coloured tile has a dot, no open tile has one
    for (var r = 0; r < game.rows.length; r++) {
      for (var i = 0; i < 5; i++) {
        expect(
          info(r, i),
          game.shownAt(r, i) == null ? findsNothing : findsOneWidget,
        );
      }
    }
    // the logic dialog gives the same reasons
    await tester.tap(find.byKey(const ValueKey('master-logic')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('you marked r as right place. red dot'),
      findsOneWidget,
    );
    expect(find.textContaining('not settled: of the'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('blind: a tile only the exact logic sets names its guesses', (
    tester,
  ) async {
    final bank = (await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    ))!;
    final game = MasterGame(
      bank: bank,
      kind: MasterKind.blind,
      length: 5,
      answer: 'empty',
      analyse: false,
    );
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: MasterPage(bank: bank, kind: MasterKind.blind, game: game),
      ),
    );
    for (final w in ['child', 'blink', 'blimp', 'minds']) {
      await play(tester, game, w);
    }
    String why() =>
        tester.widget<Text>(find.byKey(const ValueKey('tile-why'))).data!;
    // the m of blimp: an obvious rule, in words
    await tester.tap(find.byKey(const ValueKey('info-2-3')));
    await tester.pumpAndSettle();
    expect(
      why(),
      startsWith('wrong place: b, l and i are out (guesses 1 and 2); '),
    );
    await tester.tap(find.byKey(const ValueKey('dialog-close')));
    await tester.pumpAndSettle();
    // the m of minds: yellow by the exact logic, from blimp and minds (and
    // the guesses that put i, n and d out)
    expect(game.shownAt(3, 0), Mark.present);
    await tester.tap(find.byKey(const ValueKey('info-3-0')));
    await tester.pumpAndSettle();
    expect(why(), startsWith('wrong place: forced by guesses '));
    expect(why(), contains('together: no string of letters that fits'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('blind: a long press on a key says why it is coloured', (
    tester,
  ) async {
    final (_, game) = await open(tester, MasterKind.blind);
    await play(tester, game, 'vouch');
    await play(tester, game, 'crane');
    // v is ruled out
    await tester.longPress(find.text('v').last);
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('key-why'))).data,
      startsWith('grey: the counts of the guesses rule v out'),
    );
    await tester.tap(find.byKey(const ValueKey('dialog-close')));
    await tester.pumpAndSettle();
    // r was guessed: the words that fit are counted by place
    await tester.longPress(find.text('r').last);
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('key-why'))).data,
      contains('have r in a place it was guessed (2)'),
    );
    expect(tester.takeException(), isNull);
  });
}
