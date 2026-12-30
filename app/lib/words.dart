import 'dart:convert';
import 'dart:math' show exp, max;

import 'package:flutter/services.dart';

import 'modes.dart' show Draw;
import 'own_letters.dart';
import 'retired_words.dart' show ownLettersOnly, removedWords;

class Language {
  const Language(
    this.code,
    this.name,
    this.wikt,
    this.lengths, [
    this.counts = const {},
    this.flag = '',
  ]);
  final String code;
  final String name;

  /// The language's heading on en.wiktionary.org, e.g. "Norwegian Bokmål".
  final String wikt;
  final List<int> lengths;

  /// How many words the language has at each length.
  final Map<int, int> counts;

  /// `svg:<name>` (or `svg:<a>+<b>`), the flag drawn in assets/flags.
  final String flag;
}

class WordBank {
  WordBank._(
    this.language,
    this._words,
    this._weights,
    this.valid, {
    WordBank? full,
    this.curveOrigin = defaultCurveOrigin,
    this.curveWidth = defaultCurveWidth,
    this.curveFloor = 1,
    this.anyChar = false,
    this.added = const {},
    this.wellKnown = const {},
    this.wellKnownTimes = 1,
    this.spellings = const {},
  }) : _full = full;

  /// The words the list writes without a letter their spelling has (Russian ё,
  /// written е: еще), with that spelling (ещё).
  final Map<String, String> spellings;

  /// How [word] of the language [code] is spelled when its list, if it has been
  /// loaded, writes it another way (see [spellings]); null when it does not.
  static String? spellingOf(String code, String word) =>
      _cache[code]?.spellings[word];

  /// The bank before the words that are no words (the abbreviations, the
  /// respellings) were taken out, or null when none were. The dailies are drawn
  /// from it, so the draw of a day does not move when the list does; everything
  /// else (the guesses, free play, the solvers) uses this bank.
  final WordBank? _full;
  WordBank get daily => _full ?? this;

  /// A bank of other words than a language's list (the places of the themed
  /// wordle): [words] by length, most famous first, with their [weights]. Its
  /// sigmoid curve is its own: [curveOrigin] and [curveWidth].
  WordBank.custom(
    Language language,
    Map<int, List<String>> words,
    Map<int, List<int>> weights, {
    required double curveOrigin,
    required double curveWidth,
    bool anyChar = false,
    Set<String> wellKnown = const {},
  }) : this._(
         language,
         words,
         weights,
         {for (final l in words.values) ...l},
         curveOrigin: curveOrigin,
         curveWidth: curveWidth,
         anyChar: anyChar,
         wellKnown: wellKnown,
       );

  /// The words of a custom bank that more people know (the "well known" tier
  /// of the places), and how many times their chance on the curve counts.
  final Set<String> wellKnown;
  final int wellKnownTimes;

  /// This bank with the curve chance of its [wellKnown] words counted [times]
  /// over, as the geography daily draws them.
  WordBank favouring(int times) => _favouring[times] ??= WordBank._(
    language,
    _words,
    _weights,
    valid,
    full: _full,
    curveOrigin: curveOrigin,
    curveWidth: curveWidth,
    curveFloor: curveFloor,
    anyChar: anyChar,
    added: added,
    wellKnown: wellKnown,
    wellKnownTimes: times,
  );
  final _favouring = <int, WordBank>{};

  /// Whether the words are made of any characters (the equations), so no
  /// language's alphabet applies to them.
  final bool anyChar;

  final Language language;
  final Map<int, List<String>> _words;
  final Map<int, List<int>> _weights;
  final Set<String> valid;

  /// The words an answer can be at [length]: every word of that length, most
  /// frequent first. How likely each is to be drawn is [answerWeights].
  List<String> answers(int length) => _words[length] ?? const [];

  /// Every word accepted as a guess at [length], most frequent first.
  List<String> guessable(int length) => _words[length] ?? const [];

  /// How common each word of [guessable] is, in the same order.
  List<int> guessWeights(int length) => _weights[length] ?? const [];

  /// The words [withWord] put in that the list does not have. The game accepts
  /// them, but shows them as it shows any word not in the list while they are
  /// typed, so the one added answer does not stand out.
  final Set<String> added;

  /// This bank with [word] among the words of its length, as a guess and as an
  /// answer, when the list does not have it (a word a friend made up). It is
  /// last in the order, with the least weight, and kept in [added].
  WordBank withWord(String word) {
    if (valid.contains(word)) return this;
    final words = {for (final e in _words.entries) e.key: e.value};
    final weights = {for (final e in _weights.entries) e.key: e.value};
    words[word.length] = [...?words[word.length], word];
    weights[word.length] = [...?weights[word.length], 1];
    return WordBank._(
      language,
      words,
      weights,
      {...valid, word},
      full: _full,
      curveOrigin: curveOrigin,
      curveWidth: curveWidth,
      curveFloor: curveFloor,
      anyChar: anyChar,
      added: {...added, word},
      wellKnown: wellKnown,
      wellKnownTimes: wellKnownTimes,
    );
  }

  final _weightMaps = <int, Map<String, int>>{};

  /// [guessWeights] by word, for the daring of a guess (how likely it was).
  Map<String, int> weightMap(int length) => _weightMaps[length] ??= {
    for (var i = 0; i < guessable(length).length; i++)
      guessable(length)[i]: i < guessWeights(length).length
          ? guessWeights(length)[i]
          : 1,
  };

  /// How likely each word of [answers] is to be drawn as the answer: by how
  /// common it is when [frequency] is on, and equally likely when it is off.
  List<int> answerWeights(int length, {bool frequency = true}) {
    final n = answers(length).length;
    if (!frequency) return List.filled(n, 1);
    final w = _weights[length] ?? const [];
    return w.length >= n
        ? w.sublist(0, n)
        : [...w, ...List.filled(n - w.length, 1)];
  }

  final _curves = <int, List<int>>{};
  final _curveMaps = <int, Map<String, int>>{};

  /// Where the sigmoid curve is at half: the 3,000th word, whatever the size
  /// of the list (a short list most likely means an incomplete one). It falls
  /// from about full to about nothing over 1,000 words around that: [curveWidth]
  /// is the logistic scale, so the 2,500th word is at 98% and the 3,500th at 2%.
  static const defaultCurveOrigin = 3000.0;
  static const defaultCurveWidth = 125.0;
  final double curveOrigin;
  final double curveWidth;

  /// The least a word's chance on the curve can be: 1 (every word can be drawn,
  /// the far tail rarely), or 0 (the tail never is).
  final int curveFloor;

  /// The chance of each word of [answers], as a whole number up to 1,000, by a
  /// sigmoid curve on its rank by frequency: the commonest words almost equally
  /// likely, half at the origin ([curveOrigin]) and almost none
  /// 500 words past it. Whole numbers, so that every device draws the same word.
  List<int> curveWeights(int length) => _curves[length] ??= () {
    final n = answers(length).length;
    return [
      for (var i = 0; i < n; i++)
        max(
              curveFloor,
              (1000 / (1 + exp((i + 1 - curveOrigin) / curveWidth))).round(),
            ) *
            (wellKnown.contains(answers(length)[i]) ? wellKnownTimes : 1),
    ];
  }();

  /// How likely each word of [answers] is to be drawn under [draw].
  List<int> drawWeights(int length, Draw draw) => switch (draw) {
    Draw.sigmoid => curveWeights(length),
    Draw.equal => List.filled(answers(length).length, 1),
    Draw.frequency => answerWeights(length),
  };

  /// [drawWeights] by word, as the scores weigh the words still possible; null
  /// when every word is as likely as the next.
  Map<String, int>? law(int length, Draw draw) => switch (draw) {
    Draw.equal => null,
    Draw.frequency => weightMap(length),
    Draw.sigmoid => _curveMaps[length] ??= {
      for (var i = 0; i < answers(length).length; i++)
        answers(length)[i]: curveWeights(length)[i],
    },
  };

  /// Letters seen in the words of [length], for the on-screen keyboard. The
  /// English keyboard has a to z only: the few English words with an accent
  /// (café, naïve) are typed without it, see [resolve].
  Set<String> letters(int length) => {
    for (final w in _words[length] ?? const <String>[])
      for (final ch in w.split(''))
        if (anyChar ||
            (ownLettersOnly()
                ? ownLetter(language.code, ch)
                : language.code != 'en' || ownLetter('en', ch)))
          ch,
  };

  Map<String, String>? _folds;

  /// The word a typed one stands for. An English word with an accent can be
  /// typed without it: `cafe` is `café` when `cafe` is not itself a word. Any
  /// other typed word is itself.
  ///
  /// When one of the [answers] is `naïve`, `naive` is it, though a word itself:
  /// the keyboard has no accent, so the answer could not be typed otherwise.
  String resolve(String typed, {Iterable<String> answers = const []}) {
    if (anyChar || language.code != 'en') return typed;
    for (final a in answers) {
      if (a == 'naïve' && typed == 'naive') return a;
    }
    if (valid.contains(typed)) return typed;
    final folds = _folds ??= {
      for (final w in valid)
        if (!RegExp(r'^[a-z]+$').hasMatch(w))
          if (_fold(w) case final f when f != w && !valid.contains(f)) f: w,
    };
    return folds[typed] ?? typed;
  }

  static String _fold(String w) {
    const from = 'àáâãäåāçćčèéêëēìíîïīñńòóôõöøōùúûüūýÿžśšł';
    const to = 'aaaaaaaccceeeeeiiiiinnooooooouuuuuyyzssl';
    final b = StringBuffer();
    for (final ch in w.split('')) {
      final i = from.indexOf(ch);
      b.write(i < 0 ? ch : to[i]);
    }
    return b.toString();
  }

  static final _cache = <String, WordBank>{};

  /// Forgets the loaded banks, so the next load reads the lists again (tests).
  static void clearCache() => _cache.clear();
  static List<Language>? _languages;

  /// The languages, once they have been loaded (null before).
  static List<Language>? get loadedLanguages => _languages;

  static Future<List<Language>> languages() async {
    if (_languages != null) return _languages!;
    final raw = await rootBundle.loadString('assets/words/languages.json');
    _languages = [
      for (final m in jsonDecode(raw) as List)
        Language(
          m['code'] as String,
          m['name'] as String,
          m['wikt'] as String,
          [for (final n in m['lengths'] as List) n as int],
          {
            for (final e in ((m['counts'] ?? {}) as Map).entries)
              int.parse(e.key as String): e.value as int,
          },
          (m['flag'] ?? '') as String,
        ),
    ];
    return _languages!;
  }

  static Future<WordBank> load(Language lang) async {
    final hit = _cache[lang.code];
    if (hit != null) return hit;
    final raw = await rootBundle.loadString('assets/words/${lang.code}.txt');
    final words = <int, List<String>>{};
    final weights = <int, List<int>>{};
    final valid = <String>{};
    final spellings = <String, String>{};
    for (final line in const LineSplitter().convert(raw)) {
      final tab = line.indexOf('\t');
      if (tab < 0) continue;
      final w = line.substring(0, tab);
      // the weight, then for some words how it is spelled (see [spellings])
      final next = line.indexOf('\t', tab + 1);
      if (next > 0) spellings[w] = line.substring(next + 1);
      (words[w.length] ??= []).add(w);
      (weights[w.length] ??= []).add(
        int.parse(line.substring(tab + 1, next < 0 ? null : next)),
      );
      valid.add(w);
    }
    final full = WordBank._(lang, words, weights, valid, spellings: spellings);
    // the words that are only abbreviations or respellings are no guesses and
    // no free play answers: a copy of the lists without them
    // and the words with a letter the language has no key for
    final out = {
      ...removedWords(lang.code),
      if (ownLettersOnly())
        for (final w in valid)
          if (!ownWord(lang.code, w)) w,
    };
    if (out.isEmpty || !valid.any(out.contains)) {
      return _cache[lang.code] = full;
    }
    final fw = <int, List<String>>{};
    final fwt = <int, List<int>>{};
    for (final e in words.entries) {
      for (var i = 0; i < e.value.length; i++) {
        if (out.contains(e.value[i])) continue;
        (fw[e.key] ??= []).add(e.value[i]);
        (fwt[e.key] ??= []).add(weights[e.key]![i]);
      }
    }
    return _cache[lang.code] = WordBank._(
      lang,
      fw,
      fwt,
      {
        for (final w in valid)
          if (!out.contains(w)) w,
      },
      full: full,
      spellings: spellings,
    );
  }
}
