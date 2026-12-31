import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/clock.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/geography.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/name_words.dart';
import 'package:lexodle/replay.dart';
import 'package:lexodle/retired_words.dart';
import 'package:lexodle/swear_words.dart';
import 'package:lexodle/words.dart';

/// No swear word, slur, vulgar or sexual word can be guessed or drawn
/// (tools/swears.py), whatever its form; the ordinary words that look like one
/// stay; and every daily that was not one of them is what it was.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final before = dailyShift(swearsOutFrom, -1);

  void today(String date) {
    dailyClock = () => DateTime.parse('${date}T06:00:00Z');
    WordBank.clearCache();
  }

  setUp(() => today(dailySwearsOutFrom));
  tearDown(() {
    dailyClock = TrustedClock.now;
    WordBank.clearCache();
  });

  Future<WordBank> load(String code) async => WordBank.load(
    (await WordBank.languages()).firstWhere((l) => l.code == code),
  );

  test('milf and its forms are out, in every list', () async {
    for (final l in await WordBank.languages()) {
      final bank = await WordBank.load(l);
      for (final w in ['milf', 'milfs', 'milfy']) {
        expect(bank.valid, isNot(contains(w)), reason: l.code);
        expect(bank.daily.valid, isNot(contains(w)), reason: l.code);
      }
    }
  });

  // the forms the first pass let through (30 December 2026): a doubled letter
  // (crap, crappy), a plural (schlong, schlongs), a compound (seks, seksshop),
  // a verb form, and every Polish word with an ł, which no root matched
  test('the plurals, verb forms and compounds are out too', () async {
    const forms = {
      'en':
          'crappy crapola schlongs chodes tittie sexyness rapee rapers pisstake'
          ' clitoral rectal donger panties fetish topless busty fcuk fecking'
          ' cockup bigass libtard fannies rectum',
      'es': 'joputa capullos huevear zorrón pinches topless',
      'pt': 'broxou enrabar saporra',
      'fr': 'conard chieront étrons coïts fétiche pubis',
      'de': 'verkackt inzest pädophil nuttige vögelst',
      'it': 'pornazzo spompina vaffa',
      'nl': 'seksshop kontgat gelul verdomde sloerie pispot',
      'sv': 'bögjävel gruppsex slampig subbar pissöl',
      'da': 'spasser pædofile gokke',
      'nb': 'drittvær horebukk sugejobb kukken',
      'pl': 'srał szczał gwałt pieprzył ruchał zesrałem dupków cwel',
      'cs': 'úchyl nasrat dildem oplzlý striptýz',
      'hu': 'leszarja szopni perverz',
      'tr': 'yavşak sakso',
      'id': 'seksi',
      'ca': 'punyeta',
      'ru': 'отсос',
      'uk': 'збочений топлес',
    };
    for (final e in forms.entries) {
      final bank = await load(e.key);
      for (final w in e.value.split(' ')) {
        expect(isSwear(e.key, w), isTrue, reason: '${e.key} $w');
        expect(bank.valid, isNot(contains(w)), reason: '${e.key} $w');
        // (a word of the list, so it was in play before)
        expect(bank.had(w), isTrue, reason: '${e.key} $w');
      }
    }
  });

  // what the owner said to keep, with the forms (31 December 2026)
  test('nazi, nude, slag, muff and knob stay', () async {
    final bank = await load('en');
    for (final w
        in 'nazi neonazi nude nudes nudity slag slags slagged knob knobs muff'
            .split(' ')) {
      expect(isSwear('en', w), isFalse, reason: w);
      if (bank.had(w)) expect(bank.valid, contains(w));
    }
  });

  // what no word of a list may hold, so that a form nobody wrote down (a
  // plural, a verb form, a compound) cannot come in with a new list
  const roots = {
    '*': 'fuck|bitch|milf(?!oil|ulls)|blowjob|handjob|dildo|hentai|cumshot|masturb|orgasm',
    'en':
        'cunt|shit(?!ake|tim|o\$)|whore|slut|^wank|^nigg[ae]|bastard|^vagin'
        '|dickh|jizz|boobs|porn|asshole|arseh|bollock|dumbass|jackass|pussi',
    'es': '^put[ao]s?\$|mierd|cojon|pendej|follad|cabron|gilipoll|^jodi',
    'fr': 'merd(?!ez\$)|encul|salop|connard|^put(e|ain)|couill|branleu|^niqu',
    'de': 'fotze|gefickt|wichs|arschl|scheiß|nutten|pisst',
    'it': 'cazz(?!uol|ott)|puttan|merd(?!i?n?es)|coglion|stronz(?!io)|minchi',
    'pt': 'caralh|punhet|buceta|^fod[aeiou]|piroc|viadin|^merd',
    'nl': 'neuk|klootz|^kut(je|wijf|zooi)|hoeren|godver|zeik(?!ant)',
    'pl': 'kurw|pierd|jeb(?!el)|pizd|^chuj|gówn',
    'sv': 'knull|fitt[ao]|^jävl|hårdporr|^runka',
    'da': 'kusse|fisse|kneppe|røvhul',
    'nb': 'knull|fitt[ea]|jævl|føkk|pikken',
    'tr': 'orospu|^siki[kms]|amcık|yarrak|piçl',
    'ro': 'pizd|^fut(e|ut)|curv[eăi]\$|^muie',
    'cs': 'kurv|mrda|prdel|šuka|zasran|píčo',
    'id': 'kontol|ngentot|memek|bangsat|pelacur',
    'hu': 'kurv|^baszo|^fasz(a|s)|^segg|geci',
    'ca': 'collon|fotut|merd[ao]|cabron|^put(a|es)\$',
    'ru': 'пизд|бляд|мудак|жоп|говн|шлюх|^секс(а|у|ом)?\$|пенис|сперм',
    'uk': 'пизд|бляд|мудак|жоп|гівн|шлюх|^секс(у|ом)?\$|пеніс|сперм',
  };

  test('no form of one is left, by its root', () async {
    for (final l in await WordBank.languages()) {
      final bank = await WordBank.load(l);
      final root = RegExp('${roots['*']}|${roots[l.code]}');
      expect(
        [
          for (final w in bank.valid)
            if (root.hasMatch(w)) w,
        ],
        isEmpty,
        reason: l.code,
      );
      expect(bank.valid.any((w) => isSwear(l.code, w)), isFalse);
      expect(bank.daily.valid.any((w) => isSwear(l.code, w)), isFalse);
      // from 4 January too, with the plain spellings
      expect(
        bank.on('2027-01-04').valid.any((w) => isSwear(l.code, w)),
        isFalse,
      );
    }
  });

  test('ordinary words that look like one stay', () async {
    const good = {
      'en':
          'butt nude scrap cocktail peacock therapist grape shitake assess'
          ' analyst dickens hello breast lesbian cockpit sextet pushy'
          ' crape crappie direct pickle spice cocky',
      'es': 'pollo pecho computar conejo años polvo',
      'pt': 'comer veados cágado galinha coco',
      'fr': 'chatte baiser retard douche queue champ',
      'de': 'vögel schwanz marsch thüren',
      'it': 'scopo penisola cazzuola pesce inculca',
      'nl': 'discreet kreet hoera huren piste drukken seksisme',
      'sv': 'hård fart slut höra sporre sextio',
      'nb': 'fart sofaen spikker rasse',
      'pl': 'odporna zaszczyt suknia ciotka łódzki szczęka pieprz młodzik',
      'cs': 'knihovna duchovno smrdět výchovný',
      'hu': 'kolbász szarvas falusi',
      'tr': 'götürmek sıçan seksen boks',
      'ru': 'анализ страх рубля хлеба',
      'uk': 'аналіз страх рубля хліба',
    };
    for (final e in good.entries) {
      final bank = await load(e.key);
      final all = bank.dailyOn(before);
      for (final w in e.value.split(' ')) {
        expect(isSwear(e.key, w), isFalse, reason: '${e.key} $w');
        // (one of them may not be in the list at all)
        if (all.valid.contains(w)) expect(bank.valid, contains(w));
      }
    }
  });

  // it also stops at a word in play that looks like a form of one that is out and
  // that nobody has looked at (tools/swears_looked_at.txt)
  test('the generated list is what tools/swears.py writes', () {
    final r = Process.runSync('python3', ['tools/swears.py', '--check']);
    expect(r.exitCode, 0, reason: '${r.stderr}');
  });

  test('the pools of the days before keep every word', () async {
    today(before);
    final old = await load('en');
    expect(old.valid, contains('milfs'));
    today(swearsOutFrom);
    final now = await load('en');
    expect(now.valid, isNot(contains('milfs')));
    expect(now.on(before).valid, contains('milfs'));
    // a guess of a game played then is still one of that game
    expect(now.had('milfs'), isTrue);
    expect(now.had('zzzzz'), isFalse);
    // and the order the dailies are drawn by is the whole one
    expect(now.dailyOn(dailySwearsOutFrom).answers(5), old.daily.answers(5));
    GameRow game(String daily) => GameRow(
      id: 1,
      lang: 'en',
      mode: GameMode.classic,
      length: 5,
      tries: 6,
      pool: 1,
      answers: const ['crane'],
      won: true,
      at: 0,
      daily: daily,
    );
    expect(lawOfGame(now, game(before)).eligible, contains('milfs'));
    expect(
      lawOfGame(now, game(swearsOutFrom)).eligible,
      isNot(contains('milfs')),
    );
  });

  // the draw of a version of the app from before: the same words and odds, and
  // no swear word drawn again (the list has one more word, never drawn, so it
  // keeps a replay of its own)
  int oldPick(String key, WordBank bank, String code, String day) {
    final all = bank.dailyOn(day);
    return dailyCurveIndex(
      key,
      day,
      [...all.curveWeights(dailyLength), 0],
      retired: (i, ds) =>
          i < all.answers(dailyLength).length &&
          retiredAnswer(code, bank.dailyOn(ds).answers(dailyLength)[i], ds),
    );
  }

  test('a daily changes only on a day that had one of them', () async {
    for (final l in await WordBank.languages()) {
      final bank = await WordBank.load(l);
      for (final mode in [
        GameMode.classic,
        GameMode.lockdown,
        GameMode.blind,
        GameMode.liar,
      ]) {
        final key = mode == GameMode.classic
            ? l.code
            : '${l.code}|${mode.name}';
        var redrawn = 0, other = 0;
        for (var n = -30; n < 365; n++) {
          final day = dailyShift(dailySwearsOutFrom, n);
          final was = bank
              .dailyOn(day)
              .answers(dailyLength)[oldPick(key, bank, l.code, day)];
          final now = Daily.of(bank, day, mode)!.answer;
          if (n >= 0 && !bank.canAnswer(was, day)) {
            // (swapped as well: see name_words_test.dart and
            // dictionary_answers_test.dart)
            expect(isSwear(l.code, now), isFalse);
          } else if (n < 0 || !isSwear(l.code, was)) {
            if (now != was) other++;
          } else {
            redrawn++;
            expect(isSwear(l.code, now), isFalse);
          }
        }
        expect(other, 0, reason: '$key ($redrawn drawn again)');
      }
    }
  });

  test('a daily quartet, relay and duo change only for one of them', () async {
    // (the words as an older version of the app drew them, for the same days)
    for (final code in ['en', 'es', 'sv']) {
      final bank = await load(code);
      for (final mode in [GameMode.quartet, GameMode.relay, GameMode.duo]) {
        for (final day in ['2026-12-20', '2026-12-31']) {
          today(before);
          final old = DailyMulti.of(await load(code), mode, day)!.answers;
          today(dailySwearsOutFrom);
          expect(DailyMulti.of(bank, mode, day)!.answers, old);
        }
      }
    }
  });

  test('no daily of any mode is one of them, for a year', () async {
    for (final code in ['en', 'es', 'fr', 'sv', 'pl', 'ru']) {
      final bank = await load(code);
      for (var n = 0; n < 365; n++) {
        final day = dailyShift(dailySwearsOutFrom, n);
        final drawn = [
          for (final m in [
            GameMode.classic,
            GameMode.lockdown,
            GameMode.blind,
            GameMode.liar,
          ])
            Daily.of(bank, day, m)!.answer,
          if (n < 120)
            for (final m in [GameMode.quartet, GameMode.relay, GameMode.duo])
              ...DailyMulti.of(bank, m, day)!.answers,
          if (n < 60) ...DailyBlitz.of(bank, day)!.words(30),
        ];
        expect(drawn.where((w) => isSwear(code, w)), isEmpty, reason: day);
      }
    }
  });

  test('the mastermind daily answers as before, but never as one', () async {
    final bank = await load('en');
    final all = bank.dailyOn(before).answers(dailyLength);
    var same = 0, again = 0;
    for (var n = 0; n < 60; n++) {
      final day = dailyShift(dailySwearsOutFrom, n);
      final guesses = <String>[], marks = <List<Mark>>[];
      var left = all;
      for (final g in ['crane', 'moist', 'bulky', 'whelp']) {
        final old = mastermindDailyReply(left, g, 'en', day, guesses.length);
        final now = mastermindDailyAnswer(bank, day, guesses, marks, g);
        if (old.toString() == now.toString()) {
          same++;
        } else {
          // (the word drawn was one of them)
          again++;
        }
        guesses.add(g);
        marks.add(now);
        left = filterEligible(left, g, now, plain: true);
        expect(left.any(bank.daily.valid.contains), isTrue, reason: day);
      }
    }
    // (most of the others are a word no dictionary has, drawn again as well
    // from [dictionaryAnswersFrom]: see dictionary_answers_test.dart)
    expect(same, greaterThan(150));
    expect(again, lessThan(90));
  });

  test('the places named like one are no guess and no daily', () async {
    final en = (await WordBank.languages()).firstWhere((l) => l.code == 'en');
    final places = await Geography.load(en);
    final out = swearWords('places');
    expect(out, isNotEmpty);
    expect(places.valid.intersection(out), isEmpty);
    expect(places.valid, contains('lesbos'));
    // the draw still counts them, so the other days keep their place
    expect(places.dailyOn(before).valid.containsAll(out), isTrue);
    for (var n = 0; n < 400; n++) {
      final day = dailyShift(dailySwearsOutFrom, n);
      final d = Daily.of(places, day, GameMode.themed);
      if (d != null) expect(out, isNot(contains(d.answer)), reason: day);
    }
  });
}
