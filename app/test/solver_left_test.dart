import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/blind_solver.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/multi_solver.dart';
import 'package:lexodle/solver.dart';
import 'package:lexodle/split_plot.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _words = [
  'crane',
  'crate',
  'crave',
  'slate',
  'brick',
  'mount',
  'ghost',
  'plumb',
];

// some words far more common than others, so weighing them changes the figure
WordBank _bank() => WordBank.custom(
  const Language('en', 'English', 'English', [5]),
  {5: _words},
  {
    5: [900, 700, 20, 5, 3, 2, 1, 1],
  },
  curveOrigin: WordBank.defaultCurveOrigin,
  curveWidth: WordBank.defaultCurveWidth,
);

/// The figure before [tail] in the only text under [within] that has it.
String _left(WidgetTester tester, Finder within, [String tail = ' left']) {
  final text = tester.widget<Text>(
    find.descendant(of: within, matching: find.textContaining(tail)),
  );
  final plain = text.data ?? text.textSpan!.toPlainText();
  return RegExp(r'([\d.]+) left').firstMatch(plain)!.group(1)!;
}

/// Every chip, once tapped, reads the same figure as the card under it.
Future<void> _chipsMatchCard(WidgetTester tester, {required bool blind}) async {
  final keys = [
    for (final e in find.byWidgetPredicate((w) {
      final k = w.key;
      return k is ValueKey<String> && k.value.startsWith('alt-');
    }).evaluate())
      e.widget.key! as ValueKey<String>,
  ];
  expect(keys.length, greaterThanOrEqualTo(2));
  final law = _bank().law(5, Draw.frequency);
  var weighingShows = false;
  for (final key in keys) {
    await tester.tap(find.byKey(key));
    await tester.pump();
    final word = key.value.substring(4);
    final card = _left(tester, find.byType(SplitPlot), ' left on average');
    expect(card, _left(tester, find.byKey(key)), reason: word);
    final weighted = expectedPool(_words, word, weights: law, blind: blind);
    expect(card, weighted.toStringAsFixed(1), reason: word);
    final plain = expectedPool(_words, word, blind: blind);
    weighingShows |= plain.toStringAsFixed(1) != card;
  }
  expect(weighingShows, isTrue);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  // two tries left score the first chip by the chance to solve, not the split
  for (final tries in [6, 2]) {
    testWidgets('solver: card and chip agree with $tries tries', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(420, 1400));
      appState.setup(lang: 'en', length: 5, mode: GameMode.classic);
      appState.setDrawOf(GameMode.classic, Draw.frequency);
      await tester.pumpWidget(
        MaterialApp(
          home: SolverPage(bank: _bank(), tries: tries),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      await _chipsMatchCard(tester, blind: false);
    });

    testWidgets('blind solver: card and chip agree with $tries tries', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(420, 1400));
      appState.setup(lang: 'en', length: 5, mode: GameMode.classic);
      appState.setDrawOf(GameMode.classic, Draw.frequency);
      await tester.pumpWidget(
        MaterialApp(
          home: BlindSolverPage(bank: _bank(), tries: tries),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(find.textContaining('$tries tries left'), findsOneWidget);
      await _chipsMatchCard(tester, blind: true);
    });
  }

  testWidgets('quartet solver: the card weighs the words', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    appState.setup(lang: 'en', length: 5, tries: 6, mode: GameMode.quartet);
    appState.setDrawOf(GameMode.quartet, Draw.frequency);
    await tester.pumpWidget(MaterialApp(home: MultiSolverPage(bank: _bank())));
    await tester.pump(const Duration(seconds: 3));
    final word = tester.widget<SplitPlot>(find.byType(SplitPlot)).word;
    final law = _bank().law(5, Draw.frequency);
    expect(
      _left(tester, find.byType(SplitPlot), ' left on average'),
      expectedPool(_words, word, weights: law).toStringAsFixed(1),
    );
    appState.setup(mode: GameMode.classic);
  });
}
