import 'package:flutter/services.dart';

import 'analysis_worker.dart' show warmOpening;
import 'l10n/tr.dart';
import 'logic.dart' show Mark, evaluate;
import 'modes.dart' show GameMode;
import 'words.dart';

/// The lengths of the equations mode, in tiles.
const equationLengths = [6, 7, 8];

/// The length of the daily equation, and its tries.
const equationDailyLength = 8;
const equationDailyTries = 5;

/// The tries of an equation game, easy to brutal: a guess can test many numbers
/// at once, so it gets fewer than a word does. The daily is the normal one.
const equationTriesLevels = <(String name, int tries)>[
  ('easy', 7),
  ('normal', 5),
  ('hard', 4),
  ('brutal', 3),
];

/// What a character is drawn as: the times, divide and minus signs for the
/// ASCII ones; every other character is itself.
String faceOf(String ch) => switch (ch) {
  '*' => '×',
  '/' => '÷',
  '-' => '−',
  _ => ch,
};

/// The character a typed one stands for in an equation: `x` and the drawn
/// signs are the ASCII ones.
String typedEquationChar(String ch) => switch (ch) {
  'x' || '×' => '*',
  '÷' => '/',
  '−' => '-',
  _ => ch,
};

/// The equations of assets/equations (see tools/build_equations.py), as a bank
/// in the language [lang]: every equation is a valid guess and an answer, all
/// as likely as each other.
class Equations {
  const Equations._();

  static final _banks = <String, WordBank>{};

  /// How many equations there are at each length, once the bank is loaded.
  static Map<int, int> counts = const {};

  static Future<WordBank> load(Language lang) async {
    final hit = _banks[lang.code];
    if (hit != null) return hit;
    final words = <int, List<String>>{};
    for (final n in equationLengths) {
      final raw = await rootBundle.loadString('assets/equations/$n.txt');
      words[n] = [
        for (final l in raw.split('\n'))
          if (l.length == n) l,
      ];
    }
    counts = {for (final e in words.entries) e.key: e.value.length};
    return _banks[lang.code] = WordBank.custom(
      lang,
      words,
      {for (final e in words.entries) e.key: List.filled(e.value.length, 1)},
      curveOrigin: WordBank.defaultCurveOrigin,
      curveWidth: WordBank.defaultCurveWidth,
      anyChar: true,
    );
  }
}

/// Starts scoring the opening of an equations game of [length] on the worker
/// thread, on the first use of the mode (and when the length changes), so it
/// is ready, and kept on the disk for every later game, by the time the first
/// guess is made. About ten seconds at 8 tiles, nothing the screen waits for.
Future<void> warmEquations(Language lang, int length) async {
  try {
    final bank = await Equations.load(lang);
    final all = bank.guessable(length);
    if (all.isNotEmpty) warmOpening(all, all);
  } catch (_) {
    // a hint: the game scores its opening itself when it has to
  }
}

/// Whether the equations of [length] are newly in use: the mode has just been
/// chosen, or its length changed while it is.
bool equationsNewlyInUse(
  GameMode? before,
  int? lengthBefore,
  GameMode now,
  int length,
) => now == GameMode.equations && (before != now || lengthBefore != length);

/// Why [s] is not an equation of the list, in a few words: the rules a player
/// can read the fault off, or null when it breaks none of them (it is an
/// equation but not one the list has, which is only so for rules the list
/// keeps: a lone 0 is not allowed).
String? equationProblem(String s) {
  final sides = s.split('=');
  if (sides.length != 2) return tr.reviewEqOneEquals;
  final (left, right) = (sides[0], sides[1]);
  if (!RegExp(r'^[1-9]\d*$|^0$').hasMatch(right)) {
    return tr.reviewEqRightNumber;
  }
  final tokens = RegExp(r'\d+|[-+*/]').allMatches(left).map((m) => m[0]!);
  if (tokens.join() != left || left.isEmpty) return tr.reviewEqSigns;
  final list = tokens.toList();
  final shape =
      list.length.isOdd &&
      [
        for (final (i, t) in list.indexed)
          i.isEven == RegExp(r'^\d').hasMatch(t),
      ].every((b) => b);
  if (!shape) return tr.reviewEqSigns;
  if (list.length < 3) return tr.reviewEqSum;
  if (list.any(
    (t) => RegExp(r'^\d').hasMatch(t) && t.length > 1 && t[0] == '0',
  )) {
    return tr.reviewEqZeroStart;
  }
  final v = _value(list);
  if (v == null) return tr.reviewEqDivZero;
  if (v.$1 != int.parse(right) * v.$2) return tr.reviewEqEqual;
  if (list.contains('0') || right == '0') return tr.reviewEqLoneZero;
  return null;
}

/// A sum as an exact fraction (numerator, denominator), read with the order of
/// operations; null for a division by 0.
(int, int)? _value(List<String> t) {
  (int, int) norm(int n, int d) {
    final g = n.abs().gcd(d);
    return g == 0 ? (n, d) : (n ~/ g, d ~/ g);
  }

  final terms = <(int, int)>[(int.parse(t[0]), 1)];
  final signs = <String>[];
  for (var i = 1; i < t.length; i += 2) {
    final n = int.parse(t[i + 1]);
    final (a, b) = terms.last;
    switch (t[i]) {
      case '*':
        terms[terms.length - 1] = norm(a * n, b);
      case '/':
        if (n == 0) return null;
        terms[terms.length - 1] = norm(a, b * n);
      default:
        signs.add(t[i]);
        terms.add((n, 1));
    }
  }
  var (a, b) = terms.first;
  for (var i = 0; i < signs.length; i++) {
    final (c, d) = terms[i + 1];
    a = signs[i] == '+' ? a * d + c * b : a * d - c * b;
    b *= d;
    (a, b) = norm(a, b);
  }
  return (a, b);
}

/// The left of [eq] with its terms and factors put in no order: each term is
/// its sign with the factors multiplied and the factors divided by, each kept
/// as a sorted list. Two equations with the same form differ only by what is
/// commutative (`6*92=552` and `92*6=552`, `3+4*5=23` and `4*5+3=23`). Null
/// for what is not an equation.
String? commutativeForm(String eq) {
  final sides = eq.split('=');
  if (sides.length != 2) return null;
  final tokens = RegExp(r'\d+|[-+*/]').allMatches(sides[0]).map((m) => m[0]!);
  final t = tokens.toList();
  if (t.join() != sides[0] || t.length.isEven) return null;
  final terms = <String>[];
  var sign = '+';
  var times = <String>[t[0]];
  var over = <String>[];
  void close() {
    terms.add('$sign${(times..sort()).join(',')}/${(over..sort()).join(',')}');
  }

  for (var i = 1; i < t.length; i += 2) {
    final n = t[i + 1];
    switch (t[i]) {
      case '*':
        times.add(n);
      case '/':
        over.add(n);
      default:
        close();
        sign = t[i];
        times = [n];
        over = [];
    }
  }
  close();
  return '${(terms..sort()).join(';')}=${sides[1]}';
}

/// Whether [a] and [b], two different equations, are one another with only
/// what is commutative moved (the numbers of a sum or of a product in another
/// order).
bool commutativeVariant(String a, String b) {
  if (a == b) return false;
  final fa = commutativeForm(a);
  return fa != null && fa == commutativeForm(b);
}

/// The answer of an equations game once [guess] is made: [guess] itself when it
/// is a commutative variant of [answer] that every earlier clue allows (it is
/// then as right as the answer, and a player who could not tell the two apart
/// must not lose a try to the other order), else [answer]. [before] are the
/// guesses made before it, with the [marks] they were given.
String settledEquation(
  String answer,
  String guess,
  List<String> before,
  List<List<Mark>> marks,
) {
  if (!commutativeVariant(answer, guess)) return answer;
  for (var i = 0; i < before.length; i++) {
    final m = evaluate(guess, before[i]);
    final seen = marks[i];
    if (m.length != seen.length) return answer;
    for (var k = 0; k < m.length; k++) {
      if (m[k] != seen[k]) return answer;
    }
  }
  return guess;
}
