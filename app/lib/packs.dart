import 'package:flutter/services.dart';

import 'after_dark_words.dart';
import 'daily.dart' show dailyDate;
import 'geography.dart';
import 'l10n/tr.dart';
import 'modes.dart';
import 'tiles/supporter.dart' show playStore;
import 'words.dart';

/// The fewest answers a length needs: with fewer it cannot be played, and the
/// setting says why ([tooFewAnswers]).
const minTargets = 50;

/// Whether a length with this many answers can be played.
bool enoughTargets(int? answers) => (answers ?? 0) >= minTargets;

/// Why a length with [answers] answers cannot be played.
String tooFewAnswers(int? answers) =>
    tr.packTooFew(answers ?? 0, '$minTargets');

/// A set of words a game can take its guesses or its answers from.
///
/// [normal] is the language's whole list. [geography] and [afterDark] are apart
/// from it: their words are not all in it. The others are themes, a part of the
/// normal words each. A game mixes them as it likes: see [packBank].
class WordPack {
  const WordPack._(
    this.id, {
    this.langs = const {'en'},
    this.theme = false,
    this.adult = false,
  });

  /// What it is called in what is saved and sent: never changed.
  final String id;

  /// The languages that have it; empty for every one.
  final Set<String> langs;

  /// Whether its words are some of the normal ones (assets/themes).
  final bool theme;

  /// Whether only an adult who switched it on may see it.
  final bool adult;

  static const normal = WordPack._('normal', langs: {});
  static const geography = WordPack._('geography');
  static const romance = WordPack._('romance', theme: true);
  static const living = WordPack._('living', theme: true);
  static const food = WordPack._('food', theme: true);
  static const anatomy = WordPack._('anatomy', theme: true);
  static const math = WordPack._('math', theme: true);
  static const minerals = WordPack._('minerals', theme: true);

  /// Lewd slang. Its words are out of play everywhere else (swear_words.dart).
  static const afterDark = WordPack._('after_dark', adult: true);

  static const all = [
    normal,
    geography,
    romance,
    living,
    food,
    anatomy,
    math,
    minerals,
    afterDark,
  ];

  /// Whether the adult packs are open to this player: never by itself (see
  /// after_dark.dart, which says when), and never in the app of Google Play.
  static bool Function() adultsMay = () => false;

  /// Whether this player may play it, and so be shown that it is there.
  bool get open => !adult || (!playStore && adultsMay());

  bool speaks(String lang) => langs.isEmpty || langs.contains(lang);

  /// The packs to choose from in the language [lang].
  static List<WordPack> offered(String lang) => [
    for (final p in all)
      if (p.open && p.speaks(lang)) p,
  ];

  /// The pack of this [id], or null for one this version does not know.
  static WordPack? byId(String id) {
    for (final p in all) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Its name, as shown.
  String get label => switch (id) {
    'geography' => tr.gameGeography,
    'romance' => tr.packRomance,
    'living' => tr.packLiving,
    'food' => tr.packFood,
    'anatomy' => tr.packAnatomy,
    'math' => tr.packMath,
    'minerals' => tr.packMinerals,
    'after_dark' => playStore ? '' : tr.darkName,
    _ => tr.packNormal,
  };

  @override
  String toString() => 'pack $id';
}

/// Whether after dark can be played in the language [lang], by this player.
bool afterDarkIn(String lang) =>
    WordPack.afterDark.speaks(lang) && WordPack.afterDark.open;

/// The modes a free game or a versus can be of in the language [lang]: those of
/// the swipe, and after dark for who switched it on.
List<GameMode> playableModes(String lang) => [
  ...GameMode.loopFor(lang),
  if (afterDarkIn(lang)) GameMode.afterDark,
];

/// The words of after dark with how common each is. (A constant condition, so
/// that they are not in the build for Play.)
final Map<String, int> _afterDark = () {
  const text = playStore ? '' : afterDarkWords;
  return {
    for (final one in text.split(' '))
      if (one.split(':') case [final w, final n]) w: int.parse(n),
  };
}();

/// Whether [word] of [lang] is one of after dark: such a word is not saved.
bool isAfterDark(String word, String lang) =>
    WordPack.afterDark.speaks(lang) && _afterDark.containsKey(word);

/// How many answers after dark has at each length.
final Map<int, int> afterDarkCounts = () {
  final out = <int, int>{};
  for (final w in _afterDark.keys) {
    out.update(w.length, (n) => n + 1, ifAbsent: () => 1);
  }
  return out;
}();

/// Why after dark cannot be played at [length], or null when it can.
String? afterDarkTooFew(int length) => enoughTargets(afterDarkCounts[length])
    ? null
    : tooFewAnswers(afterDarkCounts[length]);

/// The words after dark is played with: any real word is a guess.
Future<WordBank> afterDarkBank(Language lang) =>
    packBank(lang, targets: {WordPack.afterDark});

/// A pack was asked for that this player may not play, or the language does not
/// have.
class PackClosed implements Exception {
  const PackClosed(this.pack);
  final WordPack pack;
  @override
  String toString() => 'PackClosed($pack)';
}

/// The words of a game: a guess is any word of [guesses] or of [targets], and
/// the answer one of [targets]. Throws [PackClosed] for a pack that is not
/// [WordPack.open] here, so no page can be given its words by mistake.
///
/// The words are those of today (a name or an obscure word is a guess and never
/// an answer, as everywhere). A game with a pack for adults in it has a bank
/// that is [WordBank.adult].
Future<WordBank> packBank(
  Language lang, {
  Set<WordPack> guesses = const {WordPack.normal},
  required Set<WordPack> targets,
}) async {
  final packs = {...guesses, ...targets};
  for (final p in packs) {
    if (!p.open || !p.speaks(lang.code)) throw PackClosed(p);
  }
  // (nothing to pick out: the language's own bank, or the places')
  if (guesses.length == 1 && targets.length == 1 && packs.length == 1) {
    if (packs.single == WordPack.normal) return WordBank.load(lang);
    if (packs.single == WordPack.geography) return Geography.load(lang);
  }
  String ids(Set<WordPack> of) =>
      (of.map((p) => p.id).toList()..sort()).join('+');
  final day = dailyDate();
  final key = '$day|${lang.code}|${ids(guesses)}|${ids(targets)}';
  if (_kept case (final k, final bank)? when k == key) return bank;

  final guess = <String, int>{}, target = <String, int>{};
  void put(Map<String, int> into, Map<String, int> words) => words.forEach(
    (w, n) => into.update(w, (m) => m > n ? m : n, ifAbsent: () => n),
  );
  for (final p in packs) {
    final (:words, :answers) = await _wordsOf(p, lang);
    put(guess, words);
    if (targets.contains(p)) put(target, answers);
  }
  final (words, weights) = _byLength(guess);
  final (answers, answerWeights) = _byLength(target);
  final bank = WordBank.packed(
    lang,
    words,
    weights,
    targets: answers,
    targetWeights: answerWeights,
    adult: packs.any((p) => p.adult),
  );
  _kept = (key, bank);
  return bank;
}

/// The last bank made, as a setup page and its game ask for the same one.
(String, WordBank)? _kept;

/// How many answers [targets] have together at each length of [lang].
Future<Map<int, int>> packCounts(Language lang, Set<WordPack> targets) async {
  final bank = await packBank(lang, guesses: targets, targets: targets);
  final day = dailyDate();
  return {
    for (final n in lang.lengths)
      n: bank.answers(n).where((w) => bank.canAnswer(w, day)).length,
  };
}

/// Each word of a pack with how common it is, and those that can be the answer.
/// The packs count in ways of their own (page views, words of film subtitles),
/// so the weights of each are made parts of a whole.
Future<({Map<String, int> words, Map<String, int> answers})> _wordsOf(
  WordPack pack,
  Language lang,
) async {
  Map<String, int> weighed(WordBank bank, {bool answers = false}) {
    final out = <String, int>{};
    final day = dailyDate();
    for (final n in lang.lengths) {
      final words = bank.guessable(n), weights = bank.guessWeights(n);
      final sum = weights.fold(0, (a, b) => a + b);
      for (final (i, w) in words.indexed) {
        if (answers && !bank.canAnswer(w, day)) continue;
        out[w] = _part(weights[i], sum);
      }
    }
    return out;
  }

  if (pack == WordPack.normal || pack == WordPack.geography) {
    final bank = pack == WordPack.normal
        ? await WordBank.load(lang)
        : await Geography.load(lang);
    return (words: weighed(bank), answers: weighed(bank, answers: true));
  }
  if (pack.theme) {
    // (a word taken out of play since the theme was made is out of it too)
    final normal = weighed(await WordBank.load(lang), answers: true);
    final raw = await rootBundle.loadString('assets/themes/${pack.id}.tsv');
    final words = {
      for (final line in raw.split('\n'))
        if (line.split('\t').first case final w when normal.containsKey(w))
          w: normal[w]!,
    };
    return (words: words, answers: words);
  }
  final weights = _afterDark;
  final sums = <int, int>{};
  weights.forEach(
    (w, n) => sums.update(w.length, (s) => s + n, ifAbsent: () => n),
  );
  final words = {
    for (final e in weights.entries)
      if (lang.lengths.contains(e.key.length))
        e.key: _part(e.value, sums[e.key.length]!),
  };
  return (words: words, answers: words);
}

int _part(int weight, int sum) {
  final part = sum == 0 ? 0 : (weight * 1000000 / sum).round();
  return part < 1 ? 1 : part;
}

(Map<int, List<String>>, Map<int, List<int>>) _byLength(Map<String, int> all) {
  final sorted = all.entries.toList()
    ..sort((a, b) {
      final n = b.value.compareTo(a.value);
      return n != 0 ? n : a.key.compareTo(b.key);
    });
  final words = <int, List<String>>{}, weights = <int, List<int>>{};
  for (final e in sorted) {
    (words[e.key.length] ??= []).add(e.key);
    (weights[e.key.length] ??= []).add(e.value);
  }
  return (words, weights);
}
