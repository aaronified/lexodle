import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/lex.dart';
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
      final plain = achievementById('relay_fast')!;
      expect(lexValueAt(plain, 3), (5 * 1.5).round());
      final eq = achievementById('equation_fast')!;
      expect([for (var i = 0; i < 3; i++) lexValueAt(eq, i)], [1, 2, 3]);
    },
  );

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
