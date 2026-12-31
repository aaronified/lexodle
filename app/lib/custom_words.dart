import 'dart:math';

import 'daily.dart' show dailyDate;
import 'geography.dart';
import 'custom_mode.dart';
import 'l10n/tr.dart';
import 'modes.dart';
import 'words.dart';

/// The word packs a custom mode can take its words from, and the words of the
/// ones it takes.

/// A pack: its [id] is kept with a mode and sent with a duel, so it never
/// changes.
class CustomPack {
  const CustomPack(this.id, this.icon, this.label, this.load, {this.only});
  final String id, icon;
  final String Function() label;
  final Future<WordBank> Function(Language lang) load;

  /// The one language it has words in; null for all of them.
  final String? only;

  bool offered(String lang) => only == null || only == lang;
}

final customPacks = <CustomPack>[
  CustomPack('normal', 'target', () => tr.customPackNormal, WordBank.load),
  CustomPack(
    'geography',
    'world',
    () => GameMode.themed.label,
    Geography.load,
    only: 'en',
  ),
];

CustomPack? customPack(String id) =>
    customPacks.where((p) => p.id == id).firstOrNull;

/// The words of a custom mode: those that can be guessed, as a bank, and those
/// that can be the answer, each of which can be guessed too.
class CustomWords {
  CustomWords._(this.bank, this._targets);

  /// Every word that can be guessed.
  final WordBank bank;
  final List<WordBank> _targets;

  /// Whether every pack of [mode] is one this version has words of in [lang].
  static bool knows(CustomMode mode, String lang) => [
    ...mode.guesses,
    ...mode.targets,
  ].every((id) => customPack(id)?.offered(lang) ?? false);

  /// These words, with [more] that can be guessed.
  CustomWords withWords(Iterable<String> more) =>
      CustomWords._(more.fold(bank, (b, w) => b.withWord(w)), _targets);

  static final _cache = <String, Future<CustomWords>>{};

  /// The words of the packs [guesses] and [targets] in [lang]. A pack that is
  /// not offered in it has none there.
  static Future<CustomWords> load(
    Language lang, {
    required List<String> guesses,
    required List<String> targets,
  }) {
    // (the lists change with the day)
    final key =
        '${dailyDate()}|${lang.code}|${guesses.join('.')}|${targets.join('.')}';
    if (_cache[key] case final hit?) return hit;
    _cache.removeWhere((k, _) => _cache.length > 6);
    return _cache[key] = _load(lang, guesses, targets)
      // (one that failed is tried again)
      ..ignore()
      ..then((_) {}, onError: (_) => _cache.remove(key));
  }

  static Future<CustomWords> _load(
    Language lang,
    List<String> guesses,
    List<String> targets,
  ) async {
    Future<List<WordBank>> banks(List<String> ids) async => [
      for (final id in ids)
        if (customPack(id) case final p? when p.offered(lang.code))
          await p.load(lang),
    ];
    final from = await banks(targets);
    final all = {...await banks(guesses), ...from};
    if (all.length == 1) return CustomWords._(all.single, from);
    final words = <int, List<String>>{}, weights = <int, List<int>>{};
    for (final n in lang.lengths) {
      final seen = <String>{};
      for (final b in all) {
        final w = b.guessable(n), by = b.guessWeights(n);
        for (final (i, word) in w.indexed) {
          if (!seen.add(word)) continue;
          (words[n] ??= []).add(word);
          (weights[n] ??= []).add(i < by.length ? by[i] : 1);
        }
      }
    }
    return CustomWords._(
      WordBank.custom(
        lang,
        words,
        weights,
        curveOrigin: WordBank.defaultCurveOrigin,
        curveWidth: WordBank.defaultCurveWidth,
      ),
      from,
    );
  }

  /// The words that can be the answer at [length], with the chance of each
  /// under [draw]. A word of two packs has the chances of both.
  ({List<String> words, List<int> weights}) answers(int length, Draw draw) {
    final chance = <String, int>{};
    for (final b in _targets) {
      var w = b.drawWeights(length, draw);
      if (draw == Draw.frequency && _targets.length > 1) {
        // how common a word is and how often a place is read are not on one
        // scale: each pack counts for as much as it has words
        final sum = w.fold(0, (a, b) => a + b);
        w = [
          for (final x in w)
            x == 0 ? 0 : max(1, (x * w.length * 1000 / sum).round()),
        ];
      }
      for (final (i, word) in b.answers(length).indexed) {
        if (w[i] > 0) chance[word] = (chance[word] ?? 0) + w[i];
      }
    }
    return (words: [...chance.keys], weights: [...chance.values]);
  }

  final _counts = <int, int>{};

  /// How many words can be the answer at [length].
  int count(int length) =>
      _counts[length] ??= answers(length, Draw.equal).words.length;
}
