import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/modes.dart';

/// [History.recover] says which chunks [History.fromJson] would refuse, so that
/// the store reads each month once. The two must agree on every kind of
/// damage, or a month with a bad row would be saved over without a copy kept.
void main() {
  GameRow game(int id, {bool unscored = false}) => GameRow(
    id: id,
    at: DateTime.utc(2026, 11, 5).millisecondsSinceEpoch + id,
    lang: 'en',
    mode: GameMode.classic,
    length: 5,
    tries: 6,
    pool: 100,
    answers: const ['crane'],
    won: true,
    unscored: unscored,
  );
  GuessRow guess(int id, [int n = 0]) =>
      GuessRow(game: id, n: n, word: 'crane', skill: 70, luck: 5);

  Map<String, Object?> chunk(List<GameRow> games, List<GuessRow> guesses) =>
      jsonDecode(
        jsonEncode({
          'games': [for (final g in games) g.toRow()],
          'guesses': [for (final g in guesses) g.toRow()],
        }),
      ) as Map<String, Object?>;

  bool refusedAlone(Object? raw) {
    try {
      History.fromJson(raw);
      return false;
    } catch (_) {
      return true;
    }
  }

  final whole = chunk([game(1), game(2)], [guess(1), guess(1, 1), guess(2)]);
  final cases = <String, Object?>{
    'whole': whole,
    'empty': chunk([], []),
    'not a map': 'history',
    'null': null,
    'a list': [1, 2],
    'no games list': {'guesses': whole['guesses']},
    'no guesses list': {'games': whole['games']},
    'games not a list': {'games': 3, 'guesses': []},
    'a bad game row': {
      'games': [
        ...whole['games']! as List,
        [1, 2],
      ],
      'guesses': whole['guesses'],
    },
    'a game row of the wrong types': {
      'games': [
        [for (final _ in (whole['games']! as List).first as List) 'x'],
      ],
      'guesses': whole['guesses'],
    },
    'a bad guess row': {
      'games': whole['games'],
      'guesses': [...whole['guesses']! as List, 'nope'],
    },
    'an id twice': chunk([game(1), game(1)], [guess(1)]),
    'a game with no guess': chunk([game(1), game(2)], [guess(1)]),
    'an unscored game with no guess': chunk(
      [game(1), game(2, unscored: true)],
      [guess(1)],
    ),
    'a guess of no game': chunk([game(1)], [guess(1), guess(9)]),
    'only a guess of no game': chunk([], [guess(9)]),
    'too many games': {'games': List.filled(historyCap + 1, 0), 'guesses': []},
  };

  test('each chunk alone is refused when fromJson refuses it', () {
    for (final MapEntry(key: name, value: raw) in cases.entries) {
      final refused = <int>{};
      History.recover([raw], refused: refused);
      expect(refused.isNotEmpty, refusedAlone(raw), reason: name);
    }
  });

  test('and among the others, whatever came before it', () {
    final all = cases.values.toList();
    for (final order in [all, all.reversed.toList()]) {
      final refused = <int>{};
      final (withSet, dropped) = History.recover(order, refused: refused);
      expect(refused, {
        for (var i = 0; i < order.length; i++)
          if (refusedAlone(order[i])) i,
      });
      // asking changes nothing of what is read
      final (plain, droppedPlain) = History.recover(order);
      expect(dropped, droppedPlain);
      expect(jsonEncode(withSet.toJson()), jsonEncode(plain.toJson()));
    }
  });

  test('some of the cases are refused and some are not', () {
    expect(refusedAlone(cases['whole']), isFalse);
    expect(refusedAlone(cases['an unscored game with no guess']), isFalse);
    expect(refusedAlone(cases['a game with no guess']), isTrue);
    expect(refusedAlone(cases['an id twice']), isTrue);
    expect(refusedAlone(cases['a bad guess row']), isTrue);
  });
}
