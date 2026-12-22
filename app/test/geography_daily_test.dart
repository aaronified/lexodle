import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/geography.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/words.dart';

void main() {
  late WordBank places;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    places = await Geography.load(
      (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
    );
  });

  String word(String date) => Daily.of(places, date, GameMode.themed)!.answer;

  test('the dailies before 2027-01-15 keep their places', () {
    const pinned = {
      '2026-10-20': 'zambo',
      '2026-10-24': 'karma',
      '2026-10-29': 'nepal',
      '2026-10-30': 'quito',
      '2026-11-12': 'hefei',
      '2026-12-01': 'elojo',
      '2026-12-22': 'biuas',
      '2026-12-31': 'lulea',
      '2027-01-01': 'thoth',
      '2027-01-13': 'ceuta',
      '2027-01-14': 'vicar',
    };
    expect({for (final d in pinned.keys) d: word(d)}, pinned);
  });

  test('from 2027-01-15 a well-known place counts four times over', () {
    final plain = places.curveWeights(dailyLength);
    final favoured = places
        .favouring(dailyKnownTimes)
        .curveWeights(dailyLength);
    final words = places.answers(dailyLength);
    for (var i = 0; i < words.length; i++) {
      final times = places.wellKnown.contains(words[i]) ? 4 : 1;
      expect(favoured[i], plain[i] * times, reason: words[i]);
    }
    expect(dailyBankOf(places, GameMode.themed, '2027-01-14'), places);
    expect(dailyBankOf(places, GameMode.classic, '2027-01-15'), places);
    expect(dailyBankOf(places, GameMode.themed, '2027-01-15'), isNot(places));
  });

  test('most dailies from 2027-01-15 are well known, none soon again', () {
    final drawn = [
      for (var i = 0; i < 200; i++) word(dailyShift(dailyKnownFrom, i)),
    ];
    final known = drawn.where(places.wellKnown.contains).length;
    expect(known, greaterThan(130));
    expect(drawn.take(dailyNoRepeat).toSet().length, dailyNoRepeat);
    // no repeat across the change either
    final around = [
      for (var i = -45; i < 45; i++) word(dailyShift(dailyKnownFrom, i)),
    ];
    expect(around.toSet().length, around.length);
  });
}
