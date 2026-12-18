import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/review_maths.dart';

void main() {
  // the app is lowercase: no sentence of the review's help starts with a
  // capital word (one-letter names such as H, N, A and B stay capitals)
  final capital = RegExp(r'\b[A-Z][a-z]+\b');

  test('the measure help is lowercase', () {
    for (final e in measureHelp.entries) {
      final h = e.value;
      for (final t in [h.intro, h.example, h.where, ...h.formulas]) {
        expect(capital.hasMatch(t), isFalse, reason: '${e.key}: $t');
      }
    }
  });

  test('the block tips are lowercase', () {
    for (final e in blockTips.entries) {
      expect(capital.hasMatch(e.value), isFalse, reason: e.key);
    }
  });
}
