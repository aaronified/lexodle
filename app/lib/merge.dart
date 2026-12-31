import 'backup.dart';
import 'collection.dart';
import 'daily.dart';
import 'history.dart';
import 'learn_log.dart';
import 'lex.dart';
import 'modes.dart';
import 'share_link.dart' show LinkGames;
import 'store.dart';

/// The rules for joining what two devices of one player hold (accounts and
/// sync). Nothing here reads or writes storage or the network: it takes two
/// [Backup]s and gives the one both devices should hold.

/// The ID of a finished game, the same on every device: when it ended, its
/// language and mode, and the first word to find (one is enough: a game can have
/// many). It is worked out from the facts of the game, so games from before sync
/// have one too, and a game that reached two devices through a backup file is
/// still one game.
///
/// [GameRow.id] will not do: it counts up on each device, so two devices use
/// the same numbers for different games. The mode is by name, as its index is
/// only known to a version that has the mode.
String gameKey(GameRow g) =>
    '${g.at}|${g.lang}|${g.mode.name}|${g.answers.first}';

/// What the player holds once [here] (this device) and [there] (the other one,
/// or the account) are joined.
///
/// - Every game is kept once. When a day's daily was played on both, the first
///   one finished counts, and the others are listed but not scored.
/// - Counts and achievements never go down. They are the higher of the two:
///   what the joined games add up to is for [AppState.rebuildAchievements] to
///   work out once the result is restored.
/// - The larger lex balance is kept, not the sum of both. Once the two have been
///   joined before, [lexBase] is the balance they had then, and what [here] has
///   gained or spent since goes on top of the balance [there].
/// - The settings and the saved words are not synced: they stay as they are
///   here.
Backup mergeBackups(Backup here, Backup there, {int? lexBase}) {
  final a = here.history ?? History(), b = there.history ?? History();
  final joined = _mergeHistory(a, b);
  final langs = {...?here.languages?.keys, ...?there.languages?.keys};
  return Backup(
    exported: here.exported.isAfter(there.exported)
        ? here.exported
        : there.exported,
    settings: here.settings,
    tiles: {...here.tiles, ...there.tiles},
    words: here.words,
    stats: _mergeStats(here.stats, a, there.stats, b, joined.history),
    achievements: keepHigher(here.achievements, there.achievements),
    languages: here.languages == null && there.languages == null
        ? null
        : {
            for (final l in langs)
              l: _mergeLanguage(
                l,
                here.languages?[l] ?? const LanguageKept(),
                there.languages?[l] ?? const LanguageKept(),
                a,
                b,
                joined.history,
              ),
          },
    history: here.history == null && there.history == null
        ? null
        : joined.history,
    learn: here.learn == null && there.learn == null
        ? null
        : _mergeLearn(here.learn ?? LearnLog(), there.learn ?? LearnLog()),
    // (null on either side is a backup from before the collection, which is
    // then collected again from the joined games)
    collected: here.collected == null || there.collected == null
        ? null
        : _mergeCollected(here.collected!, there.collected!),
    lex: _mergeLex(here.lex, there.lex, lexBase),
    linkGames: _mergeLinks(here.linkGames, there.linkGames, joined),
  );
}

/// For every achievement, the state of [a] or [b] that got further.
Map<String, AchState> keepHigher(
  Map<String, AchState> a,
  Map<String, AchState> b,
) {
  final out = Map.of(a);
  for (final e in b.entries) {
    final mine = out[e.key];
    if (mine == null || _further(e.value, mine)) out[e.key] = e.value;
  }
  return out;
}

bool _further(AchState x, AchState than) {
  if (x.times != than.times) return x.times > than.times;
  if (x.rounds != than.rounds) return x.rounds > than.rounds;
  if (x.seen.length != than.seen.length) {
    return x.seen.length > than.seen.length;
  }
  if (x.progress != than.progress) return x.progress > than.progress;
  return x.value > than.value;
}

/// The joined history, with the new row id of each old one: a history has its
/// own numbering, and the games counted from a link point into it.
typedef _Joined = ({
  History history,
  Map<int, int> hereIds,
  Map<int, int> thereIds,
});

_Joined _mergeHistory(History a, History b) {
  final from = <String, (GameRow, History)>{};
  final unscored = <String>{};
  for (final h in [a, b]) {
    for (final g in h.games) {
      final key = gameKey(g);
      // one that lost its score on either device has lost it
      if (g.unscored) unscored.add(key);
      final held = from[key];
      // the same game twice: the row whose numbers are newer
      if (held == null || g.version > held.$1.version) from[key] = (g, h);
    }
  }
  final keys = from.keys.toList()
    ..sort((x, y) {
      final byTime = from[x]!.$1.at.compareTo(from[y]!.$1.at);
      return byTime != 0 ? byTime : x.compareTo(y);
    });
  // the first of each daily keeps its score (the keys are oldest first)
  final played = <String>{};
  for (final key in keys) {
    final g = from[key]!.$1;
    if (!g.countsAsDaily || unscored.contains(key)) continue;
    if (!played.add(_dailyOf(g))) unscored.add(key);
  }
  final kept = keys.length > historyCap
      ? keys.sublist(keys.length - historyCap)
      : keys;
  final games = <GameRow>[];
  final guesses = <GuessRow>[];
  final ids = <String, int>{};
  for (final key in kept) {
    final (g, h) = from[key]!;
    final id = ids[key] = games.length;
    // through the saved form, so a field added to the row later comes along
    games.add(
      GameRow.fromJson({
        ...g.toJson(),
        'id': id,
        if (unscored.contains(key)) 'unscored': true,
      }),
    );
    guesses.addAll([for (final r in h.guessesOf(g.id)) r.withGame(id)]);
  }
  Map<int, int> idsOf(History h) => {
    for (final g in h.games) g.id: ?ids[gameKey(g)],
  };
  return (
    history: History(games: games, guesses: guesses)..markAllDirty(),
    hereIds: idsOf(a),
    thereIds: idsOf(b),
  );
}

String _dailyOf(GameRow g) => '${g.lang}|${g.mode.name}|${g.daily}';

/// The totals: the joined games, and those that are in no history any more
/// (trimmed, or from before it was kept), which cannot be told apart, so only
/// the larger number of them counts.
Stats _mergeStats(Stats a, History ah, Stats b, History bh, History joined) {
  ({int played, int wins}) of(History h) {
    var played = 0, wins = 0;
    for (final g in h.scoredGames) {
      played++;
      if (g.won) wins++;
    }
    return (played: played, wins: wins);
  }

  int most(Iterable<int> ns) => ns.reduce((x, y) => x > y ? x : y);
  final inA = of(ah), inB = of(bh), all = of(joined);
  final wins = most([
    all.wins + most([0, a.wins - inA.wins, b.wins - inB.wins]),
    a.wins,
    b.wins,
  ]);
  var run = 0, best = 0;
  for (final g in joined.scoredGames) {
    run = g.won ? run + 1 : 0;
    if (run > best) best = run;
  }
  // (with no games to read, the streak now is the one that is known)
  final streak = joined.scoredGames.isEmpty ? most([a.streak, b.streak]) : run;
  return Stats()
    ..wins = wins
    ..played = most([
      all.played + most([0, a.played - inA.played, b.played - inB.played]),
      a.played,
      b.played,
      wins,
    ])
    ..streak = streak
    ..bestStreak = most([best, streak, a.bestStreak, b.bestStreak])
    ..langsWon = {...a.langsWon, ...b.langsWon}
    ..lengthsWon = {...a.lengthsWon, ...b.lengthsWon}
    ..mastery = {
      for (final l in {...a.mastery.keys, ...b.mastery.keys})
        l: {...?a.mastery[l], ...?b.mastery[l]},
    };
}

typedef _Style = ({String? style, Set<String> held, int changes});

LanguageKept _mergeLanguage(
  String lang,
  LanguageKept a,
  LanguageKept b,
  History ah,
  History bh,
  History joined,
) {
  // the end of the last game in [mode]: whoever played last has the style of now
  int last(History h, String mode) {
    for (final g in h.games.reversed) {
      if (g.lang == lang && g.mode.name == mode) return g.at;
    }
    return -1;
  }

  _Style style(String mode, _Style x, _Style y) => (
    style:
        x.style == null || (y.style != null && last(bh, mode) > last(ah, mode))
        ? y.style
        : x.style,
    held: {...x.held, ...y.held},
    changes: x.changes > y.changes ? x.changes : y.changes,
  );

  (Map<String, int>, int) daily(
    String mode,
    (Map<String, int>, int) x,
    (Map<String, int>, int) y,
  ) => _mergeDaily(lang, mode, x, y, ah, bh, joined);

  const noStyle = (style: null, held: <String>{}, changes: 0);
  const noDaily = (<String, int>{}, 0);
  final classic = GameMode.classic.name;
  final playstyle = style(
    classic,
    (style: a.style, held: a.held ?? const {}, changes: a.changes ?? 0),
    (style: b.style, held: b.held ?? const {}, changes: b.changes ?? 0),
  );
  final log = daily(
    classic,
    (a.dailyLog ?? const {}, a.dailyBest ?? 0),
    (b.dailyLog ?? const {}, b.dailyBest ?? 0),
  );
  return LanguageKept(
    style: playstyle.style,
    held: playstyle.held,
    changes: playstyle.changes,
    styleModes: {
      for (final m in {...a.styleModes.keys, ...b.styleModes.keys})
        m: style(m, a.styleModes[m] ?? noStyle, b.styleModes[m] ?? noStyle),
    },
    dailyLog: log.$1,
    dailyBest: log.$2,
    dailyModes: {
      for (final m in {...a.dailyModes.keys, ...b.dailyModes.keys})
        m: daily(m, a.dailyModes[m] ?? noDaily, b.dailyModes[m] ?? noDaily),
    },
    achievements: keepHigher(a.achievements, b.achievements),
  );
}

/// One daily's calendar and its longest streak. A day on one device only is
/// taken from it. A day on both is as the first game finished left it; with no
/// game to tell, a day played wins over a skipped one, and the better of two.
(Map<String, int>, int) _mergeDaily(
  String lang,
  String mode,
  (Map<String, int>, int) a,
  (Map<String, int>, int) b,
  History ah,
  History bh,
  History joined,
) {
  Set<String> keysOf(History h) => {
    for (final g in h.games)
      if (g.lang == lang && g.mode.name == mode && g.isDaily) gameKey(g),
  };
  final inA = keysOf(ah), inB = keysOf(bh);
  final log = Map.of(a.$1);
  for (final e in b.$1.entries) {
    final mine = log[e.key];
    if (mine == null || e.value > mine) log[e.key] = e.value;
  }
  for (final g in joined.games) {
    if (g.lang != lang || g.mode.name != mode || !g.countsAsDaily) continue;
    final key = gameKey(g);
    final onA = inA.contains(key), onB = inB.contains(key);
    if (onA == onB) continue; // the same game on both: they agree
    final tier = (onA ? a.$1 : b.$1)[g.daily];
    if (tier != null) log[g.daily] = tier;
  }
  var best = a.$2 > b.$2 ? a.$2 : b.$2;
  for (final date in log.keys) {
    final n = dailyStreakOf(log, date);
    if (n > best) best = n;
  }
  return (log, best);
}

/// The events of both. They have no ID, so what is alike on both is taken for
/// one event reached twice: each is kept as often as the device with more of it
/// has it.
LearnLog _mergeLearn(LearnLog a, LearnLog b) {
  String keyOf(LearnEvent e) => e.toJson().toString();
  final spare = <String, int>{};
  for (final e in a.events) {
    spare.update(keyOf(e), (n) => n + 1, ifAbsent: () => 1);
  }
  final all = [...a.events];
  for (final e in b.events) {
    final key = keyOf(e), n = spare[key] ?? 0;
    if (n > 0) {
      spare[key] = n - 1;
    } else {
      all.add(e);
    }
  }
  // by day, and within a day in the order they came (a plain sort may not keep
  // that)
  final order = [for (var i = 0; i < all.length; i++) i]
    ..sort((x, y) {
      final byDay = all[x].date.compareTo(all[y].date);
      return byDay != 0 ? byDay : x.compareTo(y);
    });
  final log = LearnLog();
  for (final i in order) {
    log.add(all[i]);
  }
  return log;
}

Collection _mergeCollected(Collection a, Collection b) {
  final out = Collection();
  for (final c in [a, b]) {
    for (final l in c.languages) {
      for (final w in c.wordsOf(l).reversed) {
        out.addWord(l, w);
      }
    }
    for (final p in c.places.reversed) {
      out.addPlace(p);
    }
  }
  return out;
}

/// The lex of the side with the larger balance. Both sides may have been given
/// the same starting grant and paid for the same achievements, so a sum would
/// pay twice. With [base], the balance both had when they were last joined, the
/// change of [a] since is added to [b]: a hint bought on one device is then not
/// given back by the other. A free hint used on one is used, and what either has
/// paid today is paid.
Lex? _mergeLex(Lex? a, Lex? b, int? base) {
  if (a == null || b == null) return a ?? b;
  final (more, less) = b.balance > a.balance ? (b, a) : (a, b);
  final j = more.toJson(), other = less.toJson();
  final paid = Map<String, String>.of((j['paid'] as Map).cast());
  for (final e in (other['paid'] as Map).cast<String, String>().entries) {
    final mine = paid[e.key];
    if (mine == null || _paidMore(e.value, mine)) paid[e.key] = e.value;
  }
  return Lex.fromJson({
    ...j,
    if (base != null) ...{
      'balance': (b.balance + a.balance - base).clamp(0, lexMaxBalance),
      'ledger': _mergeLedger(a, b),
    },
    'free': a.freeHints < b.freeHints ? a.freeHints : b.freeHints,
    'activated': a.activated || b.activated,
    'veteran': a.veteran || b.veteran,
    'paid': paid,
  });
}

/// The lines of both ledgers, each once, oldest first.
List<List<Object>> _mergeLedger(Lex a, Lex b) {
  final lines =
      <String, LexEntry>{
        for (final l in [b, a])
          for (final e in l.ledger) e.toJson().join('|'): e,
      }.entries.toList()..sort((x, y) {
        final byTime = x.value.at.compareTo(y.value.at);
        return byTime != 0 ? byTime : x.key.compareTo(y.key);
      });
  return [for (final e in lines) e.value.toJson()];
}

/// Whether the payout [x] (`date|value|sum`) is later than [than], or of the
/// same day and higher.
bool _paidMore(String x, String than) {
  final p = x.split('|'), q = than.split('|');
  final byDay = p[0].compareTo(q[0]);
  if (byDay != 0) return byDay > 0;
  int value(List<String> l) => l.length > 1 ? int.tryParse(l[1]) ?? 0 : 0;
  return value(p) > value(q);
}

LinkGames? _mergeLinks(LinkGames? a, LinkGames? b, _Joined joined) {
  if (a == null && b == null) return null;
  final counted = <String, int>{};
  for (final (links, ids) in [(a, joined.hereIds), (b, joined.thereIds)]) {
    for (final e in (links?.counted ?? const <String, int>{}).entries) {
      final id = ids[e.value] ?? LinkGames.noRow;
      if ((counted[e.key] ?? LinkGames.noRow) == LinkGames.noRow) {
        counted[e.key] = id;
      }
    }
  }
  return LinkGames(counted: counted, made: {...?a?.made, ...?b?.made});
}
