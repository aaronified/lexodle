import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/store.dart';

<<<<<<< HEAD
/// The achievement a ladder belongs to. The learn ladders are written once
/// and made for every mode, so `learn_words_quartet` is `learn_words`.
String familyOf(Achievement a) {
  for (final m in GameMode.values) {
    final suffix = '_${m.name}';
    if (a.id.endsWith(suffix)) {
      return a.id.substring(0, a.id.length - suffix.length);
    }
  }
  return a.id;
}

void main() {
  test('every level name belongs to one achievement only', () {
    // name -> the family it is in, and each ladder's names must not repeat
    final owner = <String, String>{};
    final clashes = <String>[];
    for (final a in achievements) {
      final names = [for (final l in a.levels) l.name];
      expect(
        names.toSet().length,
        names.length,
        reason: 'a level name repeats in ${a.id}',
      );
      final family = familyOf(a);
      for (final n in names) {
        final before = owner[n];
        if (before != null && before != family) {
          clashes.add('"$n" is in $before and $family');
        }
        owner[n] = family;
      }
    }
    expect(clashes, isEmpty, reason: 'level names must be unique');
=======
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
>>>>>>> origin/main
  });
}
