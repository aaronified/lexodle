import 'also_words.dart';

import 'dart:convert';
import 'dart:math' show exp, max, min;

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';

import 'app_log.dart';
import 'daily.dart' show dailyDate;
import 'modes.dart' show Draw;
import 'name_words.dart';
import 'own_letters.dart';
import 'plain_spellings.dart';
import 'retired_words.dart'
    show
        dictionaryAnswersFrom,
        nameAnswer,
        ownLettersOnly,
        removedWords,
        swearsOutFrom;
import 'swear_words.dart';
import 'word_pack.dart';

/// Whether a word list is read, and its pool of the day made, off the UI
/// thread (see [WordBank.load]). The tests turn it off: a test can only wait
/// on its own thread.
bool wordsOffMainThread = true;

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
    WordBank? drawn,
    _Pools? pools,
    this.curveOrigin = defaultCurveOrigin,
    this.curveWidth = defaultCurveWidth,
    this.curveFloor = 1,
    this.anyChar = false,
    this.added = const {},
    this.wellKnown = const {},
    this.wellKnownTimes = 1,
    Map<int, List<String>>? targets,
    Map<int, List<int>>? targetWeights,
    this.adult = false,
  }) : _targets = targets,
       _targetWeights = targetWeights,
       _full = full,
       _drawn = drawn,
       _pools = pools;

  /// How [word] of the language [code] is spelled when its list, if it has been
  /// loaded, writes it without a letter its spelling has (Russian ё, written е:
  /// ещё for еще); null when it does not.
  static String? spellingOf(String code, String word) =>
      _cache[code]?.spellings[word];

  /// The bank before the words that are no words (the abbreviations, the
  /// respellings) were taken out, or null when none were. A daily is scored
  /// among its words; everything else (the guesses, free play, the solvers) uses
  /// this bank.
  final WordBank? _full;
  WordBank get daily => _full ?? this;

  /// The bank before the swear words were taken out too, or null when none were
  /// (a bank of a language has its [_pools] for that). See [dailyOn].
  final WordBank? _drawn;

  /// The pools of the language this bank is one of, or null for a bank of other
  /// words (the places, the equations).
  final _Pools? _pools;

  /// This bank as the language's list was on [date] (see [dailyPlainFrom]), with
  /// the words [withWord] put in. A bank of other words is itself.
  WordBank on(String date) {
    if (_pools == null || date.length != 10) return this;
    var b = _pools.on(date);
    if (identical(b.daily, daily)) return this;
    for (final w in added) {
      b = b.withWord(w);
    }
    return b;
  }

  /// [on] for a game of the history: the day of the [daily] it was, or else the
  /// day (in IST) it was played [at] (ms since the epoch).
  WordBank onDayOf(String daily, int at) => on(
    daily.isNotEmpty
        ? daily
        : dailyDate(DateTime.fromMillisecondsSinceEpoch(at)),
  );

  /// The whole list of [date], which its dailies are drawn from: with the words
  /// since taken out in it, so the draw of a day does not move when the pools do.
  WordBank dailyOn(String date) => _pools?.full(date) ?? _drawn ?? daily;

  /// Every word of [length] the language has or had, for a link made with a word
  /// since taken out.
  Set<String> everyWord(int length) => {
    ...?_pools?.fullBefore.answers(length),
    ...?_pools?.fullFrom.answers(length),
    ...?_drawn?.answers(length),
    ...daily.answers(length),
  };

  /// Whether [word] is a word of this bank, or was before it was taken out: a
  /// guess of a game played then is still a guess of that game.
  bool had(String word) =>
      valid.contains(word) || everyWord(word.length).contains(word);

  /// A bank of other words than a language's list (the places of the themed
  /// wordle): [words] by length, most famous first, with their [weights]. Its
  /// sigmoid curve is its own: [curveOrigin] and [curveWidth]. [drawn] is the
  /// bank before some of its words were taken out (see [had]).
  WordBank.custom(
    Language language,
    Map<int, List<String>> words,
    Map<int, List<int>> weights, {
    required double curveOrigin,
    required double curveWidth,
    bool anyChar = false,
    Set<String> wellKnown = const {},
    WordBank? drawn,
  }) : this._(
         language,
         words,
         weights,
         {for (final l in words.values) ...l},
         curveOrigin: curveOrigin,
         curveWidth: curveWidth,
         anyChar: anyChar,
         wellKnown: wellKnown,
         drawn: drawn,
       );

  /// A bank for the packs (packs.dart): [words] by length are the guesses, and
  /// only the [targets], some of them, can be the answer; both most common first
  /// with their weights. A length may have none of either.
  WordBank.packed(
    Language language,
    Map<int, List<String>> words,
    Map<int, List<int>> weights, {
    required Map<int, List<String>> targets,
    required Map<int, List<int>> targetWeights,
    bool adult = false,
  }) : this._(
         language,
         words,
         weights,
         {for (final l in words.values) ...l, ...alsoAccepted(language.code)},
         targets: targets,
         targetWeights: targetWeights,
         adult: adult,
       );

  /// The words that can be the answer, when they are not every word (a bank of
  /// packs), and how common each is.
  final Map<int, List<String>>? _targets;
  final Map<int, List<int>>? _targetWeights;

  /// Whether only some of the words can be the answer.
  bool get narrowed => _targets != null;

  /// Whether adults alone may see its words. A game of it leaves nothing behind:
  /// it is in no history, count, collection, saved word or shared link.
  final bool adult;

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
    drawn: _drawn,
    pools: _pools,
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

  /// The words an answer can be at [length]: every word of that length (of a
  /// bank of packs, its targets), most frequent first. How likely each is to be
  /// drawn is [answerWeights].
  List<String> answers(int length) => (_targets ?? _words)[length] ?? const [];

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
    final n = word.length;
    Map<int, List<T>> plus<T>(Map<int, List<T>> all, T one) => {
      ...all,
      n: [...?all[n], one],
    };
    final targets = _targets;
    if (valid.contains(word)) {
      if (targets == null || answers(n).contains(word)) return this;
    }
    final known = valid.contains(word);
    final words = known ? _words : plus(_words, word);
    final weights = known ? _weights : plus(_weights, 1);
    return WordBank._(
      language,
      words,
      weights,
      {...valid, word},
      full: _full,
      drawn: _drawn,
      pools: _pools,
      curveOrigin: curveOrigin,
      curveWidth: curveWidth,
      curveFloor: curveFloor,
      anyChar: anyChar,
      added: known ? added : {...added, word},
      wellKnown: wellKnown,
      wellKnownTimes: wellKnownTimes,
      targets: targets == null ? null : plus(targets, word),
      targetWeights: targets == null ? null : plus(_targetWeights!, 1),
      adult: adult,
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
    final w = (_targetWeights ?? _weights)[length] ?? const [];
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
    // (the packs are of every size, so theirs falls at a part of the words: half
    // at two thirds of them, and almost none for the last few)
    final (origin, width) = _targets == null
        ? (curveOrigin, curveWidth)
        : (min(curveOrigin, n * 2 / 3), min(curveWidth, max(1, n / 15)));
    return [
      for (var i = 0; i < n; i++)
        max(curveFloor, (1000 / (1 + exp((i + 1 - origin) / width))).round()) *
            (wellKnown.contains(answers(length)[i]) ? wellKnownTimes : 1),
    ];
  }();

  /// Whether [word] can be the answer of a new game: a word of a language that
  /// is only a name (see [nameAnswer]), or that no dictionary has (see
  /// [dictionaryAnswersFrom]), is a guess, and never drawn. Of a game of another
  /// day, that day's [date] counts.
  bool canAnswer(String word, [String? date]) {
    final pools = _pools;
    if (pools == null) return true;
    final odd = pools.undrawn.contains(word);
    if (!odd && !isName(language.code, word)) return true;
    final day = date ?? dailyDate();
    return !(odd && day.compareTo(dictionaryAnswersFrom) >= 0) &&
        !nameAnswer(language.code, word, day);
  }

  /// How likely each word of [answers] is to be drawn under [draw]: 0 for one
  /// that never is (see [canAnswer]).
  List<int> drawWeights(int length, Draw draw) {
    final weights = switch (draw) {
      Draw.sigmoid => curveWeights(length),
      Draw.equal => List.filled(answers(length).length, 1),
      Draw.frequency => answerWeights(length),
    };
    final day = dailyDate();
    return [
      for (final (i, w) in answers(length).indexed)
        canAnswer(w, day) ? weights[i] : 0,
    ];
  }

  /// The chance of each word under [draw], as the scores weigh the words still
  /// possible; null when every word is as likely as the next.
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

  static final _cache = <String, _Pools>{};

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
    if (hit != null) return hit.on(dailyDate());
    // (both at once: one after the other would be twice the wait)
    final [raw, undrawn] = await Future.wait([
      rootBundle.loadString('assets/words/${lang.code}.txt'),
      rootBundle.loadString('assets/words/undrawn/${lang.code}.txt'),
    ]);
    if (!isPackedWordList(raw)) {
      // built without the asset transformer: the .txt form, read line by line
      appLog.w('words', 'the ${lang.code} list is not packed');
    }
    // The list is read and today's pool made off the UI thread (in an isolate
    // where there is one, and the result comes back without a copy), so that
    // opening the first game does not hold a frame for it. The date is read
    // here: only this isolate has the clock of the dailies.
    final date = dailyDate();
    final message = (lang, raw, undrawn, date, ownLettersOnly());
    final made = wordsOffMainThread
        ? await compute(_makePools, message, debugLabel: 'words ${lang.code}')
        : _makePools(message);
    // (two loads at once must end with the same banks)
    final pools = _cache[lang.code] ??= made;
    return pools.on(dailyDate());
  }

  /// The pools of a word list, with the pool of [date] already made.
  static _Pools _makePools((Language, String, String, String, bool) message) {
    final (lang, raw, undrawn, date, ownOnly) = message;
    final (:words, :weights, :spellings) = readWordList(raw);
    final pools = _Pools(lang, words, weights, spellings, undrawn);
    // (what [ownLettersOnly] says where the pools are used, not in here)
    pools._ownOnly = ownOnly;
    pools.on(date);
    pools._ownOnly = null;
    return pools;
  }

  /// This bank without the words that are only abbreviations or respellings,
  /// which are no guesses and no free play answers, and without the words with
  /// a letter the language has no key for: a copy of the lists, or this bank
  /// when it has none of them.
  WordBank _trimmed() {
    final own = ownWordsOf(language.code);
    final out = {
      ...removedWords(language.code),
      if (_pools?._ownOnly ?? ownLettersOnly())
        for (final w in valid)
          if (!own(w)) w,
    };
    if (out.isEmpty || !valid.any(out.contains)) return this;
    return _minus(out, full: this);
  }

  /// This bank without the words of [out] at all, not even among those a daily
  /// is scored by; only its dailies are still drawn from the whole of it (see
  /// [dailyOn]). This bank when it has none of them.
  WordBank without(Set<String> out) =>
      valid.any(out.contains) ? _minus(out, drawn: _drawn ?? this) : this;

  WordBank _minus(Set<String> out, {WordBank? full, WordBank? drawn}) {
    final fw = <int, List<String>>{};
    final fwt = <int, List<int>>{};
    for (final e in _words.entries) {
      for (var i = 0; i < e.value.length; i++) {
        if (out.contains(e.value[i])) continue;
        (fw[e.key] ??= []).add(e.value[i]);
        (fwt[e.key] ??= []).add(_weights[e.key]![i]);
      }
    }
    return WordBank._(
      language,
      fw,
      fwt,
      {
        for (final w in valid)
          if (!out.contains(w)) w,
      },
      full: full,
      drawn: drawn,
      pools: _pools,
      curveOrigin: curveOrigin,
      curveWidth: curveWidth,
      curveFloor: curveFloor,
      anyChar: anyChar,
      wellKnown: wellKnown,
      wellKnownTimes: wellKnownTimes,
    );
  }
}

/// The words of [text], which white space sets apart: the very set that
/// `{...text.split(RegExp(r'\s+'))}` makes (with the empty word that a text
/// that is empty, or that starts or ends with white space, leaves it), read in
/// one pass over the text with no pattern.
Set<String> wordsBetweenSpaces(String text) {
  final out = <String>{};
  final n = text.length;
  var start = -1;
  for (var i = 0; i < n; i++) {
    final c = text.codeUnitAt(i);
    if ((c > 0x20 && c < 0xa0) || !_isWhiteSpace(c)) {
      if (start < 0) start = i;
    } else if (start >= 0) {
      out.add(text.substring(start, i));
      start = -1;
    } else if (i == 0) {
      out.add('');
    }
  }
  // (the last word, or the empty one after the white space that ends the text)
  out.add(start < 0 ? '' : text.substring(start));
  return out;
}

/// What `\s` of a pattern takes for white space.
bool _isWhiteSpace(int c) =>
    (c >= 0x09 && c <= 0x0d) ||
    c == 0x20 ||
    c == 0xa0 ||
    c == 0x1680 ||
    (c >= 0x2000 && c <= 0x200a) ||
    c == 0x2028 ||
    c == 0x2029 ||
    c == 0x202f ||
    c == 0x205f ||
    c == 0x3000 ||
    c == 0xfeff;

/// The two pools of a language: as its list is, for the days before
/// [dailyPlainFrom], and with the plain spelling of its borrowed words in their
/// place (see [plainSpellings]) from that day. The order and the weights are the
/// same in both. Each is played without its swear words from [swearsOutFrom],
/// and is drawn from with them (see [WordBank.dailyOn]). Each is made when it is
/// first asked for.
class _Pools {
  _Pools(
    this.language,
    this.words,
    this.weights,
    this.spellings,
    String undrawn,
  ) : _undrawnText = undrawn;
  final Language language;
  final Map<int, List<String>> words;
  final Map<int, List<int>> weights;

  /// The words the list writes without a letter their spelling has, with that
  /// spelling (see [WordBank.spellingOf]).
  final Map<String, String> spellings;

  /// The words that are guesses and never the answer from
  /// [dictionaryAnswersFrom] (see [WordBank.canAnswer]).
  /// Split out of its file when first asked for: only [WordBank.canAnswer]
  /// reads it, and no game needs it to open.
  late final Set<String> undrawn = () {
    final words = wordsBetweenSpaces(_undrawnText!);
    _undrawnText = null;
    return words;
  }();
  String? _undrawnText;

  /// What [ownLettersOnly] is to say while the first pool is made off the UI
  /// thread, where the clock of the dailies is not; null at any other time.
  bool? _ownOnly;

  WordBank _bank(Map<int, List<String>> words) => WordBank._(
    language,
    words,
    weights,
    {for (final l in words.values) ...l, ...alsoAccepted(language.code)},
    pools: this,
  );

  /// The whole list, before any word was taken out.
  late final fullBefore = _bank(words);

  late final fullFrom = () {
    final has = fullBefore.valid;
    final plain = {
      for (final e in (plainSpellings[language.code] ?? const {}).entries)
        // (a list built again may have the plain spelling by itself)
        if (!has.contains(e.value)) e.key: e.value,
    };
    if (plain.isEmpty) return fullBefore;
    return _bank({
      for (final e in words.entries)
        e.key: [for (final w in e.value) plain[w] ?? w],
    });
  }();

  late final before = fullBefore._trimmed();
  late final from = identical(fullFrom, fullBefore)
      ? before
      : fullFrom._trimmed();

  late final beforeClean = _clean(fullBefore);
  late final fromClean = identical(fullFrom, fullBefore)
      ? beforeClean
      : _clean(fullFrom);

  WordBank _clean(WordBank all) =>
      all.without(swearWords(language.code))._trimmed();

  WordBank full(String date) => _isPlain(date) ? fullFrom : fullBefore;
  WordBank on(String date) => date.compareTo(swearsOutFrom) >= 0
      ? (_isPlain(date) ? fromClean : beforeClean)
      : (_isPlain(date) ? from : before);

  static bool _isPlain(String date) => date.compareTo(dailyPlainFrom) >= 0;
}
