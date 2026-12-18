import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/store.dart';

void main() {
  test('a quartet earns no two achievements of the same name (#268)', () {
    // a fast win in six guesses earns both the quartet time and four at
    // once: the end sheet must not show two rows with one name
    final quartet = [
      for (final a in allAchievements)
        if (a.tag == GameMode.quartet) a,
    ];
    expect(
      quartet.map((a) => a.id),
      containsAll(['quartet_time', 'once_four']),
    );
    final owner = <String, String>{};
    for (final a in quartet) {
      for (final l in a.levels) {
        final other = owner.putIfAbsent(l.name, () => a.id);
        expect(other, a.id, reason: '"${l.name}" names $other and ${a.id}');
      }
    }
  });
}
