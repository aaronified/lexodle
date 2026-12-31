import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/analysis_worker.dart';
import 'package:lexodle/bundled_opening.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/equations.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/words.dart';

/// The opening that ships with the app (see docs/wiki/Developing.md).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // the pool as it is now, and the big one of the days before, which their
  // games are still reviewed by
  const dates = [dailyEquationNoTimesZeroFrom, dailyEquationZeroFrom];
  final pools = <String, List<String>>{};
  setUpAll(() async {
    final en = (await WordBank.languages()).firstWhere((l) => l.code == 'en');
    for (final date in dates) {
      final bank = await Equations.load(en, date: date);
      pools[date] = bank.guessable(equationDailyLength);
    }
  });

  test('the bundled openings are of the pools as they are', () {
    for (final words in pools.values) {
      final asset = bundledOpeningAsset(
        openingKeyOf(words, words, null, false),
      );
      // failing here: the pool changed, make the file again
      expect(File(asset).existsSync(), isTrue, reason: 'missing $asset');
      expect(File(asset).lengthSync(), 8 + words.length * 4);
    }
    expect(Directory('assets/openings').listSync(), hasLength(dates.length));
  });

  for (final (date, off) in [
    for (final d in dates)
      for (final o in [false, true]) (d, o),
  ]) {
    test('the opening of $date is read, not scored (worker: $off)', () async {
      final words = pools[date]!;
      final before = analyseOffMainThread;
      analyseOffMainThread = off;
      addTearDown(() => analyseOffMainThread = before);
      final clock = Stopwatch()..start();
      final land = await analyseOffThread(
        words,
        words,
        answer: words.first,
        useDisk: true,
      );
      // only an analysis read back is partial: it was not scored here
      expect(land.partial, isTrue);
      expect(land.top, isNotEmpty);
      // scoring takes minutes; reading, the key and a few exact picks do not
      expect(clock.elapsed, lessThan(const Duration(seconds: 30)));
    });
  }
}
