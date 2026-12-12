import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/lex.dart';
import 'package:lexodle/medal.dart';
import 'package:lexodle/store.dart';

void main() {
  test(
    'tiers pay 1, 2, 3 and 5, and the lucky top tiers 10 before the mode',
    () {
      // (id, what the top tier pays: 10 times the mode's multiplier)
      for (final (id, top) in [
        ('equation_fast', 10),
        ('mastermind_fast', 10),
        ('blind_fast', 20),
        ('classic_time', 10),
      ]) {
        final a = achievementById(id)!;
        expect(a.count, 4, reason: id);
        expect(lexValueAt(a, a.count - 1), top, reason: id);
      }
      // a level that is rare in real play pays more than its medal
      final luck = achievementById('luck')!;
      expect(lexValueAt(luck, 3), 10);
      expect(lexValueAt(luck, 0), 1);
      final relay = achievementById('relay_fast')!;
      expect(lexValueAt(relay, 3), (11 * 1.5).round());
      // every level pays at least its medal and never less than the one below
      for (final a in achievements) {
        var last = 0;
        for (var i = 0; i < a.count; i++) {
          final v = lexValueAt(a, i);
          if (a.levels[i].lex != null) continue;
          expect(v, greaterThanOrEqualTo(last), reason: '${a.id} $i');
          expect(
            v,
            greaterThanOrEqualTo(medalValue(a.levels[i].medal)),
            reason: '${a.id} $i',
          );
          last = v;
        }
      }
      final eq = achievementById('equation_fast')!;
      expect([for (var i = 0; i < 3; i++) lexValueAt(eq, i)], [1, 2, 3]);
    },
  );

  test('every streak pays 5, 15, 20 and 25 before its mode', () {
    for (final id in ['streak', 'daily_streak', 'relay_win_streak']) {
      final a = achievementById(id)!;
      expect(
        [for (var i = 0; i < 4; i++) lexValueAt(a, i)],
        [
          for (final b in [5, 15, 20, 25])
            (b * (id.startsWith('relay') ? 1.5 : 1)).round(),
        ],
        reason: id,
      );
    }
  });

  test('the one-offs that repeated a tier are gone', () {
    for (final id in [
      'once_mind',
      'once_equation',
      'once_third_eye',
      'once_lightning',
    ]) {
      expect(achievementById(id), isNull, reason: id);
    }
  });
}
