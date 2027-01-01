import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/words.dart';

/// A word list read off the UI thread (as the app reads it) makes the very
/// bank that one read on it does.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    wordsOffMainThread = false;
    dailyClock = DateTime.now;
    WordBank.clearCache();
  });

  test(
    'the same words, weights and dailies, on the thread or off it',
    () async {
      final langs = await WordBank.languages();
      for (final code in ['en', 'de', 'ru']) {
        final lang = langs.firstWhere((l) => l.code == code);
        // a day before the swear words went, one after, and one after the
        // letters a language has no key for went
        for (final day in [
          DateTime.utc(2026, 10, 24),
          DateTime.utc(2027, 1, 2),
          DateTime.utc(2027, 2, 10),
        ]) {
          dailyClock = () => day;
          final banks = <WordBank>[];
          for (final off in [false, true]) {
            WordBank.clearCache();
            wordsOffMainThread = off;
            banks.add(await WordBank.load(lang));
          }
          final [on, off] = banks;
          expect(off.valid.length, on.valid.length, reason: '$code $day');
          expect(off.valid.containsAll(on.valid), isTrue);
          for (final n in lang.lengths) {
            expect(off.answers(n), on.answers(n), reason: '$code $n $day');
            expect(
              off.drawWeights(n, Draw.sigmoid),
              on.drawWeights(n, Draw.sigmoid),
              reason: '$code $n $day',
            );
          }
          final date = dailyDate();
          expect(Daily.of(off, date)?.answer, Daily.of(on, date)?.answer);
          // a pool of another day is made on the thread, from the same lists
          expect(
            Daily.of(off.on('2026-12-30'), '2026-12-30')?.answer,
            Daily.of(on.on('2026-12-30'), '2026-12-30')?.answer,
          );
        }
      }
    },
  );
}
