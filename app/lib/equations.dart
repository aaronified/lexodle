import 'package:flutter/services.dart';

import 'analysis_worker.dart' show warmOpening;
import 'daily.dart'
    show dailyDate, dailyEquationNoTimesZeroFrom, dailyEquationZeroFrom;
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

/// Whether a lone 0 is a number of an equation on [date] (today when null or
/// empty): from [dailyEquationZeroFrom].
bool equationsAllowZero([String? date]) => _from(dailyEquationZeroFrom, date);

/// Whether an equation of [date] (today when null or empty) may multiply or
/// divide with a 0: until [dailyEquationNoTimesZeroFrom].
bool equationsAllowTimesZero([String? date]) =>
    !_from(dailyEquationNoTimesZeroFrom, date);

bool _from(String day, String? date) =>
    (date == null || date.isEmpty ? dailyDate() : date).compareTo(day) >= 0;

/// A lone 0 in an equation: a 0 with no digit beside it.
final _loneZero = RegExp(r'(?<!\d)0(?!\d)');

/// A lone 0 next to a times or a divide sign, so its whole term is 0 whatever
/// the other numbers of it are.
final _timesZero = RegExp(r'(?<!\d)0[*/]|[*/]0(?!\d)');

/// Whether [equation] multiplies or divides with a 0. One that only comes to 0
/// (`8-2*4=0`), or adds or takes away 0, does not.
bool timesZero(String equation) => _timesZero.hasMatch(equation);

/// The equations by the dates they are for.
typedef _Pools = ({WordBank before, WordBank zero, WordBank from});

/// The equations of assets/equations (see tools/build_equations.py), as a bank
/// in the language [lang]: every equation is a valid guess and an answer, all
/// as likely as each other. There are three pools: before
/// [dailyEquationZeroFrom] the lists without the lines with a lone 0; then the
/// lists as they are; and from [dailyEquationNoTimesZeroFrom] without the lines
/// that multiply or divide with a 0 ([timesZero]). [date] picks the pool (today
/// when null).
class Equations {
  const Equations._();

  static final _banks = <String, _Pools>{};

  static WordBank _on(_Pools pools, [String? date]) => !equationsAllowZero(date)
      ? pools.before
      : equationsAllowTimesZero(date)
      ? pools.zero
      : pools.from;

  /// How many equations there are today at each length, once a bank is loaded.
  static Map<int, int> get counts {
    if (_banks.isEmpty) return const {};
    final bank = _on(_banks.values.first);
    return {for (final n in equationLengths) n: bank.answers(n).length};
  }

  static Future<WordBank> load(Language lang, {String? date}) async {
    var pools = _banks[lang.code];
    if (pools == null) {
      // read together: one wait, however many of the files are big enough to
      // be decoded on another thread
      final raws = await Future.wait([
        for (final n in equationLengths)
          rootBundle.loadString('assets/equations/$n.txt'),
      ]);
      final words = <int, List<String>>{
        for (final (i, n) in equationLengths.indexed)
          n: [
            for (final l in raws[i].split('\n'))
              if (l.length == n) l,
          ],
      };
      // two loads at once (the warm-up and the screen) must end with the same
      // banks: [bankFor] knows a pool by being one of them
      Map<int, List<String>> without(RegExp out) => {
        for (final e in words.entries)
          e.key: [
            for (final l in e.value)
              if (!out.hasMatch(l)) l,
          ],
      };
      final zero = _bankOf(lang, words);
      pools = _banks[lang.code] ??= (
        before: _bankOf(lang, without(_loneZero)),
        zero: zero,
        // (a game or a link of the days before still has its equations)
        from: _bankOf(lang, without(_timesZero), drawn: zero),
      );
    }
    return _on(pools, date);
  }

  /// The pool of [date] in the language of [bank], when [bank] is one of the
  /// equation pools; any other bank is returned as it is.
  static WordBank bankFor(WordBank bank, [String? date]) {
    final pools = _banks[bank.language.code];
    if (pools == null ||
        !(identical(bank, pools.before) ||
            identical(bank, pools.zero) ||
            identical(bank, pools.from))) {
      return bank;
    }
    return _on(pools, date);
  }

  /// [bankFor] for a game of the history: the day of the daily it was, or else
  /// the day (in IST) it was played [at] (ms since the epoch).
  static WordBank bankOfGame(WordBank bank, String daily, int at) => bankFor(
    bank,
    daily.isNotEmpty
        ? daily
        : dailyDate(DateTime.fromMillisecondsSinceEpoch(at)),
  );

  static WordBank _bankOf(
    Language lang,
    Map<int, List<String>> words, {
    WordBank? drawn,
  }) => WordBank.custom(
    lang,
    words,
    {for (final e in words.entries) e.key: List.filled(e.value.length, 1)},
    curveOrigin: WordBank.defaultCurveOrigin,
    curveWidth: WordBank.defaultCurveWidth,
    anyChar: true,
    drawn: drawn,
  );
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
/// keeps: see [equationsAllowZero] and [equationsAllowTimesZero]). [date] is the
/// day of the game (today when null).
String? equationProblem(String s, {String? date}) {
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
  if (!equationsAllowZero(date) && (list.contains('0') || right == '0')) {
    return tr.reviewEqLoneZero;
  }
  if (!equationsAllowTimesZero(date) && timesZero(s)) {
    return tr.reviewEqTimesZero;
  }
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
