import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/diy.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/geography.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/ui.dart' show markColors;
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({'seenHowTo': true}));

  group('blind feedback counts', () {
    test('marks are the same whichever letters they are on', () {
      // prism: r in place; crane gives the same count as grate would
      final a = evaluate('prism', 'crane', blind: true);
      expect(a.where((m) => m == Mark.correct).length, 1);
      expect(a.where((m) => m == Mark.present).length, 0);
      expect(evaluate('crane', 'nacre', blind: true), [
        Mark.correct,
        Mark.present,
        Mark.present,
        Mark.present,
        Mark.present,
      ]);
      // greens first, then yellows, then absents
      final m = evaluate('plate', 'pleat', blind: true);
      expect(m.map((x) => x.index).toList(), [0, 0, 1, 1, 1]);
    });

    test('the words left are those with the same two counts', () {
      const words = ['plate', 'peace', 'place', 'spate', 'stale', 'later'];
      final marks = evaluate('plate', 'place', blind: true);
      final left = filterEligible(words, 'place', marks, blind: true);
      expect(left, containsAll(['plate', 'peace']));
      // the colour version tells plate from peace; the counts cannot
      final colour = filterEligible(words, 'place', evaluate('plate', 'place'));
      expect(colour, isNot(contains('peace')));
    });

    test('a guess splits the words into at most the count pairs', () {
      final words = [
        'crane',
        'slate',
        'trace',
        'react',
        'caret',
        'cater',
        'prism',
        'plate',
        'pleat',
        'place',
        'spate',
        'stale',
        'later',
        'alert',
      ];
      final colour = SplitContext(words, null).stats('crane');
      final blind = SplitContext(words, null, blind: true).stats('crane');
      expect(blind.groups, lessThanOrEqualTo(colour.groups));
      expect(blind.h, lessThanOrEqualTo(colour.h + 1e-9));
      // the answer's group is found by the counts too
      final landed = SplitContext(
        words,
        null,
        blind: true,
      ).stats('crane', answer: 'react');
      expect(landed.landedMass, greaterThan(0));
    });
  });

  group('diy links', () {
    test('every letter is four digits and the word comes back', () {
      for (final w in [
        'crane',
        'zürich',
        'łódź',
        'ő'
            'rség',
        'aaaaa',
      ]) {
        final d = diyEncode(w);
        expect(d.length, w.runes.length * 4);
        expect(diyDecode(d), w);
      }
    });

    test('a repeated letter does not repeat its digits', () {
      final d = diyEncode('aaaa');
      final four = [for (var i = 0; i < 16; i += 4) d.substring(i, i + 4)];
      expect(four.toSet().length, 4);
    });

    test('the link names the language, the tries and the word', () {
      final p = DiyPuzzle('fr', 'élève', 8);
      expect(p.link, contains('#/diy?l=fr&t=8&w='));
      final back = DiyPuzzle.parse(Uri.parse(routeOf(p.link)));
      expect(back?.word, 'élève');
      expect(back?.lang, 'fr');
      expect(back?.tries, 8);
      expect(DiyPuzzle.parse(Uri.parse('/diy?l=fr&t=8&w=12')), isNull);
      expect(DiyPuzzle.parse(Uri.parse('/diy?l=fr&t=8')), isNull);
    });
  });

  group('geography', () {
    late WordBank places;
    setUp(() async {
      final en = (await WordBank.languages()).firstWhere((l) => l.code == 'en');
      places = await Geography.load(en);
    });

    test('every length has at least 1,500 answers to draw from', () {
      for (final n in [4, 5, 6, 7, 8]) {
        expect(places.answers(n).length, greaterThan(2000), reason: '$n');
      }
    });

    test('a place is known by its short form and its long one', () {
      // "Indus River", "Lake Erie" and "Mount Etna" are guessed as the short
      // names too, and the long form is kept where it fits the length
      for (final w in ['indus', 'nile', 'danube', 'everest', 'erie', 'etna']) {
        expect(places.valid, contains(w), reason: w);
      }
      expect(places.valid, contains('lakeerie'));
      expect(Geography.placeOf('indus')?.kind, 'river');
      expect(Geography.placeOf('indus')?.name, 'Indus River');
      expect(Geography.placeOf('sahara')?.kind, 'desert');
    });

    test('places are the only valid words', () {
      expect(places.valid, contains('spain'));
      expect(places.valid, isNot(contains('trick')));
      final spain = Geography.placeOf('spain')!;
      expect(spain.kind, 'country');
      expect(spain.link.toString(), contains('wikipedia.org'));
    });

    test('the draw curve keeps the best 500 likely and thins past 650', () {
      final w = places.curveWeights(5);
      expect(w.first, greaterThan(990));
      expect(w[499], greaterThan(700));
      expect(w[549], inInclusiveRange(450, 550));
      expect(w[649], lessThan(100));
      expect(w[800], lessThan(10));
    });

    test('the far tail of the places keeps a small chance each', () {
      for (final n in [5, 6, 7]) {
        final w = places.curveWeights(n);
        expect(w.last, 1, reason: '$n letters');
        expect(w.every((x) => x >= 1), isTrue);
        final tail = w.where((x) => x == 1).length;
        expect(tail / w.fold(0, (a, x) => a + x), lessThan(.05));
      }
    });
  });

  group('the games', () {
    Future<void> open(
      WidgetTester tester,
      GameMode mode,
      WordBank bank,
      String answer,
      int tries,
    ) async {
      await tester.binding.setSurfaceSize(const Size(420, 1700));
      await appState.load();
      appState.endNumbersOpen = true;
      appState.lex.veteran = true; // every step is open
      appState.setup(lang: 'en', length: 5, mode: mode);
      await tester.pumpWidget(
        MaterialApp(
          home: GamePage(
            bank: bank,
            mode: mode,
            practice: true,
            daily: Daily('', answer, length: 5, tries: tries),
          ),
          onGenerateRoute: onGenerateRoute,
        ),
      );
      await tester.pump();
    }

    Future<void> guess0(WidgetTester tester, String w) async {
      for (final ch in w.split('')) {
        await tester.sendKeyEvent(
          LogicalKeyboardKey(ch.codeUnitAt(0)),
          character: ch,
        );
        await tester.pump();
      }
    }

    Future<void> guess(WidgetTester tester, String w) async {
      for (final ch in w.split('')) {
        await tester.sendKeyEvent(
          LogicalKeyboardKey(ch.codeUnitAt(0)),
          character: ch,
        );
        await tester.pump();
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
    }

    testWidgets('the end panel has a bar to drag it down, and a double tap '
        'maximises it', (tester) async {
      final bank = (await tester.runAsync(
        () async => WordBank.load(
          (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
        ),
      ))!;
      await open(tester, GameMode.blind, bank, 'prism', 10);
      await guess(tester, 'prism');
      expect(find.text('solved in 1 of 10'), findsOneWidget);
      // the panel rises in 0.24 seconds (at once in a test)
      await tester.pump(const Duration(milliseconds: 400));
      final handle = find.byKey(const ValueKey('panel-handle'));
      expect(handle, findsOneWidget);
      final screen =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;
      // the panel starts at half the screen; a drag down makes it smaller
      await tester.drag(handle, const Offset(0, 100));
      await tester.pump();
      final dragged = tester
          .getSize(find.byKey(const ValueKey('over-panel')))
          .height;
      expect(dragged, lessThan(screen * .5));
      expect(dragged, greaterThanOrEqualTo(96));
      // a double tap maximises it, and another goes back
      await tester.tap(handle);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(handle);
      await tester.pump();
      expect(
        tester.getSize(find.byKey(const ValueKey('over-panel'))).height,
        screen * .75,
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(handle);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(handle);
      await tester.pump();
      expect(
        tester.getSize(find.byKey(const ValueKey('over-panel'))).height,
        screen * .5,
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('scrolling the end panel raises it to 75% of the screen, then '
        'scrolls its text; the boards never move', (tester) async {
      final bank = (await tester.runAsync(
        () async => WordBank.load(
          (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
        ),
      ))!;
      await open(tester, GameMode.blind, bank, 'prism', 10);
      await guess(tester, 'prism');
      await tester.pump(const Duration(milliseconds: 400));
      final screen =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;
      final panel = find.byKey(const ValueKey('over-panel'));
      double height() => tester.getSize(panel).height;
      final board = find.byType(GestureDetector).first;
      final firstTile = tester.getTopLeft(find.text('p').first);
      expect(height(), screen * .5);
      // (anywhere in the panel: its text moves under the finger)
      final text = panel;
      // the text up: the panel rises first, and stops at 75% of the screen
      await tester.drag(text, const Offset(0, -100));
      await tester.pump();
      expect(height(), greaterThan(screen * .5));
      expect(height(), lessThanOrEqualTo(screen * .5 + 100));
      await tester.drag(text, const Offset(0, -2000));
      await tester.pump();
      expect(height(), screen * .75);
      // the boards stayed where they were
      expect(tester.getTopLeft(find.text('p').first), firstTile);
      expect(board, findsWidgets);
      // the text down: back to the top first, then the panel drops
      await tester.fling(text, const Offset(0, 3000), 3000);
      await tester.pumpAndSettle();
      expect(height(), lessThan(screen * .75));
      expect(tester.getTopLeft(find.text('p').first), firstTile);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('blind shows two counts and no tile colours', (tester) async {
      final bank = (await tester.runAsync(
        () async => WordBank.load(
          (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
        ),
      ))!;
      await open(tester, GameMode.blind, bank, 'prism', 10);
      await guess(tester, 'crane');
      // prism has the r of crane in place and no other letter of it
      expect(
        tester
            .widget<Text>(
              find.descendant(
                of: find.byKey(const ValueKey('count-0-g')),
                matching: find.byType(Text),
              ),
            )
            .data,
        '1',
      );
      expect(
        tester
            .widget<Text>(
              find.descendant(
                of: find.byKey(const ValueKey('count-0-y')),
                matching: find.byType(Text),
              ),
            )
            .data,
        '0',
      );
    });

    testWidgets(
      'blind: the counts are as big as the tiles, and a tap pencils a colour',
      (tester) async {
        final bank = (await tester.runAsync(
          () async => WordBank.load(
            (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
          ),
        ))!;
        await open(tester, GameMode.blind, bank, 'prism', 10);
        await guess(tester, 'crane');
        // the two counts are squares of the tile's size
        final tile = tester.getSize(find.byKey(const ValueKey('tile-0-0')));
        expect(tester.getSize(find.byKey(const ValueKey('count-0-g'))), tile);
        expect(tester.getSize(find.byKey(const ValueKey('count-0-y'))), tile);
        // a tap on a letter of a submitted guess cycles its colour: grey,
        // yellow, green, none
        final scheme = Theme.of(tester.element(find.byType(GamePage)))
            .colorScheme;
        Color? fill() {
          final box =
              tester
                      .widget<Container>(
                        find
                            .descendant(
                              of: find.byKey(const ValueKey('tile-0-2')),
                              matching: find.byType(Container),
                            )
                            .first,
                      )
                      .decoration
                  as BoxDecoration;
          return box.color;
        }

        expect(fill(), isNull);
        // crane has one green and no yellow: the cycle passes the yellow by
        for (final mark in [Mark.absent, Mark.correct]) {
          await tester.tap(find.byKey(const ValueKey('tile-0-2')));
          await tester.pump();
          expect(fill(), markColors(scheme, mark).$1, reason: '$mark');
        }
        // a swipe to the left along the row clears its colours
        for (var t = 0; t < 2; t++) {
          await tester.tap(find.byKey(const ValueKey('tile-0-2')));
          await tester.pump();
        }
        expect(fill(), isNotNull);
        await tester.drag(
          find.byKey(const ValueKey('tile-0-2')),
          const Offset(-120, 0),
        );
        await tester.pump();
        expect(fill(), isNull);
        // none, then grey, green, and none again
        await tester.tap(find.byKey(const ValueKey('tile-0-2')));
        await tester.pump();
        expect(fill(), markColors(scheme, Mark.absent).$1);
        await tester.tap(find.byKey(const ValueKey('tile-0-2')));
        await tester.pump();
        expect(fill(), markColors(scheme, Mark.correct).$1);
        await tester.tap(find.byKey(const ValueKey('tile-0-2')));
        await tester.pump();
        expect(fill(), isNull);
        // the notes are only notes: the counts do not change
        expect(
          tester
              .widget<Text>(
                find.descendant(
                  of: find.byKey(const ValueKey('count-0-g')),
                  matching: find.byType(Text),
                ),
              )
              .data,
          '1',
        );
      },
    );

    testWidgets(
      'blind: the counts fix tiles (a dot), a pencil that cannot be gets red dots',
      (tester) async {
        final bank = (await tester.runAsync(
          () async => WordBank.load(
            (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
          ),
        ))!;
        await open(tester, GameMode.blind, bank, 'prism', 10);
        appState.setup(blindAssist: true);
        await guess(tester, 'crane');
        Finder dot(String kind, int r, int i) => find.descendant(
          of: find.byKey(ValueKey('tile-$r-$i')),
          matching: find.byKey(ValueKey('$kind-dot')),
        );
        // crane has one green: one pencilled green is fine (the red dots past
        // the counts are in the pencil tests: a tap passes a full colour by).
        // grey, then green
        await tester.tap(find.byKey(const ValueKey('tile-0-1')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('tile-0-1')));
        await tester.pump();
        expect(dot('wrong', 0, 1), findsNothing);
        expect(dot('wrong', 0, 0), findsNothing);
        // a swipe clears the row, and the dots with it
        await tester.drag(
          find.byKey(const ValueKey('tile-0-2')),
          const Offset(-120, 0),
        );
        await tester.pump();
        expect(dot('wrong', 0, 1), findsNothing);
        expect(dot('wrong', 0, 2), findsNothing);
        // vouch has no right letter: its tiles are grey, dotted and fixed
        await guess(tester, 'vouch');
        final scheme = Theme.of(tester.element(find.byType(GamePage)))
            .colorScheme;
        Color? fill(int r, int i) =>
            (tester
                        .widget<Container>(
                          find
                              .descendant(
                                of: find.byKey(ValueKey('tile-$r-$i')),
                                matching: find.byType(Container),
                              )
                              .first,
                        )
                        .decoration
                    as BoxDecoration)
                .color;
        expect(dot('helper', 1, 0), findsOneWidget);
        expect(fill(1, 0), markColors(scheme, Mark.absent).$1);
        await tester.tap(find.byKey(const ValueKey('tile-1-0')));
        await tester.pump();
        expect(fill(1, 0), markColors(scheme, Mark.absent).$1);
        // the c of crane is the c of vouch: out, so grey and fixed too
        expect(dot('helper', 0, 0), findsOneWidget);
        expect(fill(0, 0), markColors(scheme, Mark.absent).$1);
        // a swipe along a row leaves what the counts fixed
        await tester.drag(
          find.byKey(const ValueKey('tile-1-2')),
          const Offset(-120, 0),
        );
        await tester.pump();
        expect(fill(1, 0), markColors(scheme, Mark.absent).$1);
        await tester.pump(const Duration(seconds: 3));
      },
    );

    testWidgets(
      'blind: at the end a wrongly pencilled tile keeps its colour and has a red edge',
      (tester) async {
        final bank = (await tester.runAsync(
          () async => WordBank.load(
            (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
          ),
        ))!;
        await open(tester, GameMode.blind, bank, 'prism', 10);
        appState.setup(blindAssist: true);
        await guess(tester, 'crane');
        // crane has no green and one yellow: the second tap on the c is
        // yellow (grey, then yellow), and the c is not in prism
        await tester.tap(find.byKey(const ValueKey('tile-0-0')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('tile-0-0')));
        await tester.pump();
        BoxDecoration deco(int r, int i) =>
            tester
                    .widget<Container>(
                      find
                          .descendant(
                            of: find.byKey(ValueKey('tile-$r-$i')),
                            matching: find.byType(Container),
                          )
                          .first,
                    )
                    .decoration
                as BoxDecoration;
        final scheme = Theme.of(tester.element(find.byType(GamePage)))
            .colorScheme;
        final pencilled = deco(0, 0).color;
        expect(deco(0, 0).border, isNull, reason: 'not over yet');
        await guess(tester, 'prism');
        await tester.pumpAndSettle(const Duration(seconds: 1));
        // the c keeps the colour the player gave it, with the red edge
        expect(deco(0, 0).color, pencilled);
        expect(pencilled, isNot(markColors(scheme, Mark.absent).$1));
        expect((deco(0, 0).border as Border).top.color, scheme.error);
        // a tile left plain has no red edge
        expect((deco(0, 1).border as Border?)?.top.color, isNot(scheme.error));
      },
    );

    testWidgets(
      'blind: the game fixes what is obvious, and leaves the rest open',
      (tester) async {
        final bank = (await tester.runAsync(
          () async => WordBank.load(
            (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
          ),
        ))!;
        await open(tester, GameMode.blind, bank, 'empty', 10);
        appState.setup(blindAssist: true);
        for (final w in ['child', 'blink', 'blimp', 'minds']) {
          await guess(tester, w);
        }
        final scheme = Theme.of(tester.element(find.byType(GamePage)))
            .colorScheme;
        Finder dot(String kind, int r, int i) => find.descendant(
          of: find.byKey(ValueKey('tile-$r-$i')),
          matching: find.byKey(ValueKey('$kind-dot')),
        );
        Color? fill(int r, int i) =>
            (tester
                        .widget<Container>(
                          find
                              .descendant(
                                of: find.byKey(ValueKey('tile-$r-$i')),
                                matching: find.byType(Container),
                              )
                              .first,
                        )
                        .decoration
                    as BoxDecoration)
                .color;
        // blimp: b, l, i are out (child and blink have no right letter), so
        // its two right letters are m and p, and with no green both are
        // yellow: fixed for the player, by the obvious rules
        for (final i in [3, 4]) {
          expect(dot('helper', 2, i), findsOneWidget);
          expect(fill(2, i), markColors(scheme, Mark.present).$1);
        }
        // minds has one right letter, m or s. that it is the m (blimp put m
        // in the word) takes two guesses weighed together: the game leaves
        // both tiles to the player
        expect(dot('helper', 3, 0), findsNothing);
        expect(fill(3, 0), isNull);
        expect(dot('helper', 3, 4), findsNothing);
        expect(fill(3, 4), isNull);
        // the m of blimp is yellow on the board: a grey on the m of minds is a
        // letter grey and yellow, so a red dot, though the deduction that
        // settles the tile is not given away
        // (the cycle passes the green by: the counts have none). grey, then
        // yellow
        await tester.tap(find.byKey(const ValueKey('tile-3-0')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('tile-3-0')));
        await tester.pump();
        expect(fill(3, 0), markColors(scheme, Mark.present).$1);
        expect(dot('wrong', 3, 0), findsNothing);
        // yellow, then none (the green is passed), then grey
        await tester.tap(find.byKey(const ValueKey('tile-3-0')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('tile-3-0')));
        await tester.pump();
        expect(fill(3, 0), markColors(scheme, Mark.absent).$1);
        expect(dot('wrong', 3, 0), findsOneWidget);
        await tester.pump(const Duration(seconds: 3));
      },
    );

    testWidgets(
      'blind: a double tap on the counts locks the pencilled greens',
      (tester) async {
        final bank = (await tester.runAsync(
          () async => WordBank.load(
            (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
          ),
        ))!;
        await open(tester, GameMode.blind, bank, 'prism', 10);
        await guess(tester, 'crane');
        Finder lockOn(int i) => find.descendant(
          of: find.byKey(ValueKey('tile-1-$i')),
          matching: find.byType(SvgPicture),
        );
        // nothing pencilled: nothing to lock
        final counts = find.byKey(const ValueKey('counts-0'));
        await tester.tap(counts);
        await tester.pump(const Duration(milliseconds: 60));
        await tester.tap(counts);
        await tester.pumpAndSettle();
        expect(lockOn(1), findsNothing);
        // pencil the r green (two taps: grey, then green), then double tap
        // the counts
        await tester.tap(find.byKey(const ValueKey('tile-0-1')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('tile-0-1')));
        await tester.pump();
        await tester.tap(counts);
        await tester.pump(const Duration(milliseconds: 60));
        await tester.tap(counts);
        await tester.pumpAndSettle();
        expect(lockOn(1), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('tile-1-1')),
            matching: find.text('r'),
          ),
          findsOneWidget,
        );
        expect(lockOn(0), findsNothing);
      },
    );

    testWidgets('shift locks and unlocks the letter under the cursor', (
      tester,
    ) async {
      final bank = (await tester.runAsync(
        () async => WordBank.load(
          (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
        ),
      ))!;
      await open(tester, GameMode.classic, bank, 'prism', 6);
      Finder lockOn(int i) => find.descendant(
        of: find.byKey(ValueKey('tile-0-$i')),
        matching: find.byType(SvgPicture),
      );
      await guess0(tester, 'c');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(lockOn(0), findsNothing);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(lockOn(0), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(lockOn(0), findsNothing);
    });

    testWidgets('no letter stays locked once the game is over', (tester) async {
      final bank = (await tester.runAsync(
        () async => WordBank.load(
          (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
        ),
      ))!;
      await open(tester, GameMode.classic, bank, 'prism', 6);
      Finder lockOn(int r, int i) => find.descendant(
        of: find.byKey(ValueKey('tile-$r-$i')),
        matching: find.byType(SvgPicture),
      );
      // lock the r of the first guess, then win with the second
      await guess0(tester, 'grade');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      for (var i = 0; i < 3; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      }
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(lockOn(1, 1), findsOneWidget, reason: 'locked for the next guess');
      await guess(tester, 'prism');
      for (var i = 0; i < 5; i++) {
        expect(lockOn(2, i), findsNothing);
      }
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('tile-2-1')),
          matching: find.text('r'),
        ),
        findsNothing,
      );
    });

    testWidgets('themed takes only places, and every guess has an info dot', (
      tester,
    ) async {
      final places = (await tester.runAsync(() async {
        final en = (await WordBank.languages()).firstWhere(
          (l) => l.code == 'en',
        );
        return Geography.load(en);
      }))!;
      await open(tester, GameMode.themed, places, 'spain', 6);
      await guess(tester, 'trick');
      expect(find.text('not a place name'), findsOneWidget);
      expect(find.byKey(const ValueKey('place-dot-0')), findsNothing);
      for (var i = 0; i < 5; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
        await tester.pump();
      }
      await guess(tester, 'egypt');
      await tester.tap(find.byKey(const ValueKey('place-dot-0')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('place-kind')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('place-kind'))).data,
        'country · Egypt',
      );
    });
  });
}
