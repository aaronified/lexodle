import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/lex.dart';
import 'package:lexodle/store.dart';

void main() {
  test('the top speed tiers of equations and mastermind pay 20 lex', () {
    for (final id in ['equation_fast', 'mastermind_fast']) {
      final a = achievementById(id)!;
      expect(lexValueAt(a, a.count - 1), 20, reason: id);
      expect(lexValueAt(a, 0), lessThan(20), reason: id);
    }
  });

  test('the one-offs that repeated a top tier are gone', () {
    expect(achievementById('once_mind'), isNull);
    expect(achievementById('once_equation'), isNull);
  });
}
