import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/review.dart';
import 'package:lexodle/words.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a blind review shows the real colours and the two counts', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    final bank = (await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    ))!;
    final pool = bank.answers(5);
    final answer = pool[3];
    var eligible = pool;
    final guesses = [pool[10], pool[20]];
    final marks = <List<Mark>>[], metrics = <GuessMetrics>[];
    final befores = <List<String>>[];
    for (final g in guesses) {
      final m = evaluate(answer, g, blind: true);
      final after = filterEligible(eligible, g, m, blind: true);
      metrics.add(scoreGuess(eligible, g, after.length, blind: true));
      befores.add(eligible);
      marks.add(m);
      eligible = after;
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: ReviewPage(
          record: GameRecord(
            bank: bank,
            length: 5,
            poolSize: 500,
            answer: answer,
            guesses: guesses,
            marks: marks,
            metrics: metrics,
            befores: befores,
            finalEligible: eligible,
            won: false,
            blind: true,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 10));
    String n(String key) => tester
        .widget<Text>(
          find.descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byType(Text),
          ),
        )
        .data!;
    // only the guesses up to the step are shown
    for (var i = 0; i < 1; i++) {
      expect(
        n('count-$i-g'),
        '${marks[i].where((m) => m == Mark.correct).length}',
      );
      expect(
        n('count-$i-y'),
        '${marks[i].where((m) => m == Mark.present).length}',
      );
    }
  });

  testWidgets(
    'the picks share one right edge for the words and another for the skill',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 1700));
      final bank = (await tester.runAsync(
        () async => WordBank.load(
          (await WordBank.languages()).firstWhere((l) => l.code == 'fr'),
        ),
      ))!;
      // a short game against a known answer
      final pool = bank.answers(4);
      final answer = pool[3];
      var eligible = pool;
      final guesses = [pool[10], pool[20]];
      final marks = <List<Mark>>[], metrics = <GuessMetrics>[];
      final befores = <List<String>>[];
      for (final g in guesses) {
        final m = evaluate(answer, g);
        final after = filterEligible(eligible, g, m);
        metrics.add(scoreGuess(eligible, g, after.length));
        befores.add(eligible);
        marks.add(m);
        eligible = after;
      }
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: ReviewPage(
            record: GameRecord(
              bank: bank,
              length: 4,
              poolSize: 500,
              answer: answer,
              guesses: guesses,
              marks: marks,
              metrics: metrics,
              befores: befores,
              finalEligible: eligible,
              won: false,
            ),
          ),
        ),
      );
      await tester.pump(
        const Duration(seconds: 10),
      ); // the picks are worked out

      bool isKey(Widget w, String prefix) =>
          w is Text &&
          w.key is ValueKey &&
          (w.key as ValueKey).value.toString().startsWith(prefix);
      final words = find.byWidgetPredicate((w) => isKey(w, 'skill-word-'));
      final skills = find.byWidgetPredicate((w) => isKey(w, 'skill-value-'));
      final n = words.evaluate().length;
      expect(n, greaterThanOrEqualTo(2), reason: 'several picks are listed');
      expect(skills.evaluate().length, n);

      final wordEdges = [
        for (var i = 0; i < n; i++) tester.getTopRight(words.at(i)).dx,
      ];
      final skillEdges = [
        for (var i = 0; i < n; i++) tester.getTopRight(skills.at(i)).dx,
      ];
      // the top pick is set larger than the rest, but every word ends in the
      // same place, and every skill ends in the same place, to the right of them
      expect(wordEdges.reduce(max) - wordEdges.reduce(min), lessThan(.01));
      expect(skillEdges.reduce(max) - skillEdges.reduce(min), lessThan(.01));
      expect(skillEdges.first, greaterThan(wordEdges.first));
      // and the skill numbers are not part of the words
      for (var i = 0; i < n; i++) {
        expect(
          tester.getTopLeft(skills.at(i)).dx,
          greaterThanOrEqualTo(wordEdges[i]),
        );
      }
    },
  );

  testWidgets(
    'on the last try the picks are only words that fit the clues, all equal',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 1700));
      final bank = (await tester.runAsync(
        () async => WordBank.load(
          (await WordBank.languages()).firstWhere((l) => l.code == 'fr'),
        ),
      ))!;
      final pool = bank.answers(4);
      final answer = pool[3];
      var eligible = pool;
      // three tries, the last one a word that still fits the clues
      final g1 = pool[10], g2 = pool[20];
      final guesses = [g1, g2];
      final marks = <List<Mark>>[], metrics = <GuessMetrics>[];
      final befores = <List<String>>[];
      void play(String g, {bool last = false}) {
        final m = evaluate(answer, g);
        final after = filterEligible(eligible, g, m);
        metrics.add(
          scoreGuess(
            eligible,
            g,
            after.length,
            finalTry: last,
            solved: g == answer,
          ),
        );
        befores.add(eligible);
        marks.add(m);
        eligible = after;
      }

      guesses.forEach(play);
      final third = eligible.firstWhere((w) => w != answer);
      guesses.add(third);
      final fitting = List.of(eligible);
      play(third, last: true);
      expect(fitting.length, greaterThan(2), reason: 'several words fit');

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: ReviewPage(
            initialStep: 2,
            record: GameRecord(
              bank: bank,
              length: 4,
              poolSize: 500,
              answer: answer,
              guesses: guesses,
              marks: marks,
              metrics: metrics,
              befores: befores,
              finalEligible: eligible,
              won: false,
              tries: 3,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 10));

      bool isPick(Widget w) =>
          w is Text &&
          w.key is ValueKey &&
          (w.key as ValueKey).value.toString().startsWith('skill-word-');
      final shown = [
        for (final e in find.byWidgetPredicate(isPick).evaluate())
          ((e.widget as Text).key as ValueKey).value.toString().substring(
            'skill-word-'.length,
          ),
      ];
      expect(shown, isNotEmpty);
      for (final w in shown) {
        expect(fitting, contains(w), reason: '$w does not fit the clues');
      }
      // at most three, as on every other step
      expect(shown.length, min(fitting.length, 3));
      expect(find.byKey(const ValueKey('pick-each')), findsOneWidget);
      expect(find.textContaining('equally likely'), findsOneWidget); // the note
      // all at the same chance, 1 in the number that fit
      final chance = 100 / fitting.length;
      final shownChance = chance < 10
          ? '${chance.toStringAsFixed(1)}%'
          : '${chance.round()}%';
      for (final w in shown) {
        final t = tester.widget<Text>(find.byKey(ValueKey('skill-value-$w')));
        expect(t.data, shownChance);
      }
      // luck at the last try is the chance of the pick, not the pool landed in
      expect(
        metrics.last.luck,
        closeTo(-100 / fitting.length, 1e-9),
        reason: 'a wrong pick among n words: minus the 1 in n chance',
      );
      expect(find.textContaining('last try:'), findsOneWidget);
      // the plot of the possible words is on the last step...
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('freq-plot')),
        300,
      );
      expect(find.byKey(const ValueKey('freq-plot')), findsOneWidget);
      // the earlier steps keep the ranked picks (words that split best)
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(find.byKey(const ValueKey('pick-each')), findsNothing);
      // ...and on every step
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('freq-plot')),
        300,
      );
      expect(find.byKey(const ValueKey('freq-plot')), findsOneWidget);
    },
  );

  testWidgets(
    'the table has a risk column, a number where there was a choice',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 1700));
      final bank = (await tester.runAsync(
        () async => WordBank.load(
          (await WordBank.languages()).firstWhere((l) => l.code == 'fr'),
        ),
      ))!;
      final pool = bank.answers(4);
      final answer = pool[3];
      var eligible = pool;
      // two guesses that are words from the list (so they could have been the
      // answer) with tries left, and then the answer itself
      final guesses = [pool[10], pool[20], answer];
      final marks = <List<Mark>>[], metrics = <GuessMetrics>[];
      final befores = <List<String>>[];
      for (var i = 0; i < guesses.length; i++) {
        final g = guesses[i];
        final m = evaluate(answer, g);
        final after = filterEligible(eligible, g, m);
        metrics.add(
          scoreGuess(
            eligible,
            g,
            after.length,
            triesLeft: 6 - i,
            solved: g == answer,
          ),
        );
        befores.add(eligible);
        marks.add(m);
        eligible = after;
      }
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: ReviewPage(
            record: GameRecord(
              bank: bank,
              length: 4,
              poolSize: 500,
              answer: answer,
              guesses: guesses,
              marks: marks,
              metrics: metrics,
              befores: befores,
              finalEligible: eligible,
              won: true,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 10)); // the analysis lands
      expect(find.byKey(const ValueKey('head-risk')), findsOneWidget);
      // the first guess was made with a choice and a risk worked out: its row
      // shows a whole number in that column (words, skill, risk)
      final row = find.byKey(const ValueKey('row-0'));
      final texts = tester
          .widgetList<Text>(
            find.descendant(of: row, matching: find.byType(Text)),
          )
          .map((t) => t.data ?? '')
          .skip(4) // the four letters of the guess
          .toList();
      // words left, skill, risk; the type is an icon, or a dot when the guess
      // was counted as none
      expect(
        texts,
        hasLength(4),
        reason: 'words left, skill, risk, and the dot of a guess with no type',
      );
      expect(int.tryParse(texts[2]), isNotNull, reason: 'risk: ${texts[2]}');
      expect(find.byKey(const ValueKey('head-type')), findsOneWidget);
      expect(
        find.descendant(
          of: row,
          matching: find.byKey(const ValueKey('type-0')),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('a tap on a row of the table keeps the page where it is', (
    tester,
  ) async {
    // a screen too short for the page, so that it scrolls
    await tester.binding.setSurfaceSize(const Size(420, 500));
    final bank = (await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    ))!;
    final pool = bank.answers(5);
    final answer = pool[3];
    var eligible = pool;
    final guesses = [pool[10], pool[20], pool[30]];
    final marks = <List<Mark>>[], metrics = <GuessMetrics>[];
    final befores = <List<String>>[];
    for (final g in guesses) {
      final m = evaluate(answer, g);
      final after = filterEligible(eligible, g, m);
      metrics.add(scoreGuess(eligible, g, after.length));
      befores.add(eligible);
      marks.add(m);
      eligible = after;
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: ReviewPage(
          record: GameRecord(
            bank: bank,
            length: 5,
            poolSize: 500,
            answer: answer,
            guesses: guesses,
            marks: marks,
            metrics: metrics,
            befores: befores,
            finalEligible: eligible,
            won: false,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 10));
    final scroll = find.byType(ListView).first;
    await tester.drag(scroll, const Offset(0, -300));
    await tester.pump();
    double offset() => tester
        .state<ScrollableState>(
          find.descendant(of: scroll, matching: find.byType(Scrollable)).first,
        )
        .position
        .pixels;
    final before = offset();
    expect(before, greaterThan(0));
    await tester.ensureVisible(find.byKey(const ValueKey('row-2')));
    await tester.pump();
    final at = offset();
    await tester.tap(find.byKey(const ValueKey('row-2')));
    await tester.pump();
    expect(offset(), at, reason: 'a tap on a row does not scroll to the top');
  });
}
