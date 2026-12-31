// "spot the lie": every board has one set of lies, and only one, that fits the
// words the game accepts.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/spot_lie.dart';
import 'package:lexodle/spot_page.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<WordBank> bankOf(String code) async => WordBank.load(
    (await WordBank.languages()).firstWhere((l) => l.code == code),
  );

  for (final code in ['en', 'fr', 'de', 'es']) {
    test('$code: brute force finds one set of lies, at 3 to 6 rows', () async {
      final bank = await bankOf(code);
      final plain = code == 'en';
      final accepted = bank.guessable(5);
      var made = 0;
      for (var size = spotMinRows; size <= spotMaxRows; size++) {
        for (final seed in [1, 2]) {
          final board = await makeSpotBoard(
            answers: bank.answers(5),
            weights: List.filled(bank.answers(5).length, 1),
            accepted: accepted,
            size: size,
            rng: Random(seed * 100 + size),
            plain: plain,
            attempts: 2000,
          );
          if (board == null) continue;
          made++;
          expect(board.rows, hasLength(size));
          var fits = 0;
          for (final w in accepted) {
            // the lies if [w] were the word: one differing tile in every row
            final lies = <int>[];
            for (final row in board.rows) {
              final real = evaluate(w, row.guess, plain: plain);
              final off = [
                for (var i = 0; i < real.length; i++)
                  if (real[i] != row.shown[i]) i,
              ];
              if (off.length != 1) break;
              lies.add(off.single);
            }
            if (lies.length != board.rows.length) continue;
            fits++;
            expect(lies, [
              for (final row in board.rows) row.lie!.at,
            ], reason: '$code size $size seed $seed');
          }
          expect(fits, board.fits);
          expect(fits, greaterThan(0));
        }
      }
      expect(made, greaterThanOrEqualTo(4), reason: code);
    }, timeout: const Timeout(Duration(minutes: 5)));
  }

  testWidgets('a wrong tile says so, and the lies are caught one by one', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
    appState.setup(lang: 'en', length: 5);
    SpotPage.size = spotMinRows;
    addTearDown(() => SpotPage.size = spotMinRows);
    await tester.binding.setSurfaceSize(const Size(420, 1100));
    final bank = (await tester.runAsync(() => bankOf('en')))!;
    await tester.pumpWidget(MaterialApp(home: SpotPage(bank: bank, seed: 2)));
    final first = find.byKey(const ValueKey('spot-tile-0-0'));
    for (var i = 0; i < 2000 && first.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(first, findsOneWidget);
    expect(appState.spotSeen, isTrue);
    final next = find.byKey(const ValueKey('spot-next'));
    String said() =>
        tester.widget<Text>(find.byKey(const ValueKey('spot-say'))).data!;
    for (var r = 0; r < spotMinRows; r++) {
      expect(next, findsNothing);
      // tap along the row until its lie is found
      for (var i = 0; i < 5; i++) {
        await tester.tap(find.byKey(ValueKey('spot-tile-$r-$i')));
        await tester.pumpAndSettle();
        if (!said().startsWith('not that tile')) break;
      }
    }
    await tester.pumpAndSettle();
    expect(next, findsOneWidget);
    expect(SpotPage.size, spotMinRows + 1);
  });
}
