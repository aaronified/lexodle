import 'medal.dart';
import 'modes.dart' show GameMode;
import 'store.dart';

/// Lex, the hint currency (issue #89): earned with achievements, spent on
/// hints. This file is the logic only; [AppState] keeps one [Lex] and saves it.

/// The three hints and what each costs in lex.
enum HintKind {
  grey(10),
  yellow(25),
  green(50);

  const HintKind(this.price);
  final int price;

  static HintKind? named(Object? n) {
    for (final k in values) {
      if (k.name == n) return k;
    }
    return null;
  }
}

/// A new player starts with this many free hints (the first one is a free
/// trial; see the issue comments).
const startingFreeHints = 1;

/// A player with this many games at activation is a veteran and sees lex at
/// once; a new player sees it after the first game (see AppState.lexUnlocked).
const lexUnlockGames = 10;

/// The most lex a player can hold: what would take the balance past it is not
/// paid.
const lexMaxBalance = 250;

/// The most ledger lines kept (the oldest go first), to bound what is saved.
const lexLedgerCap = 500;

/// What a medal earns: bronze 1, silver 2, gold 3, platinum 5.
int medalValue(Medal m) => switch (m) {
  Medal.bronze => 1,
  Medal.silver => 2,
  Medal.gold => 3,
  Medal.platinum => 5,
};

/// What a mode's achievements pay beyond their medal: the slow, hard modes pay
/// more (blind and quartet double, relay half as much again).
double lexMultiplier(GameMode? m) => switch (m) {
  GameMode.blind || GameMode.quartet => 2,
  GameMode.relay => 1.5,
  _ => 1,
};

/// What [a], at its level, pays in lex: the lex its level names (a one-time
/// achievement), else its medal's value times its mode's multiplier, rounded.
int lexValue(Achievement a) {
  if (a.levels.isEmpty) return medalValue(Medal.bronze);
  final l = a.levels[a.level];
  return l.lex ??
      ((l.base ?? medalValue(l.medal)) * lexMultiplier(a.tag)).round();
}

/// What level [i] of [a] pays.
int lexValueAt(Achievement a, int i) => lexValue(a.atLevel(i));

/// What every level held would have paid under the old rule: the medal's value
/// alone, with no multiplier and no one-time lex.
int heldMedalValue(Iterable<Map<String, AchState>> held) {
  var total = 0;
  for (final states in held) {
    for (final e in states.entries) {
      final a = achievementById(e.key);
      final times = e.value.times;
      if (a == null || times <= 0) continue;
      if (a.levels.isEmpty) {
        total += medalValue(Medal.bronze);
        continue;
      }
      for (var i = 0; i < times && i < a.count; i++) {
        total += medalValue(a.levels[i].medal);
      }
    }
  }
  return total;
}

/// The one-time starting grant of a veteran: the sum of the [medalValue] of
/// every achievement level already held. [held] is the achievement states
/// (the global ones, and each language's). A level held is one below
/// [AchState.times]; an achievement without levels counts as one bronze once
/// earned.
///
/// AWAITING PRODUCT CONFIRMATION: the formula is not final (issue #89, the
/// last comment). In particular this counts every level held (bronze, silver,
/// gold and platinum of one achievement all pay), in every language, not only
/// the highest level of each.
int veteranGrant(Iterable<Map<String, AchState>> held) {
  var total = 0;
  for (final states in held) {
    for (final e in states.entries) {
      final a = achievementById(e.key);
      final times = e.value.times;
      if (a == null || times <= 0) continue;
      if (a.levels.isEmpty) {
        total += medalValue(Medal.bronze);
        continue;
      }
      for (var i = 0; i < times && i < a.count; i++) {
        total += lexValueAt(a, i);
      }
    }
  }
  return total;
}

/// One hint bought (or taken free) in a game.
class HintPurchase {
  HintPurchase(this.kind, this.free, this.guesses);
  final HintKind kind;

  /// Paid with a free hint, not lex.
  final bool free;

  /// How many guesses the game had when it was taken.
  final int guesses;
}

/// The hints one game has used, for the game screen to hold. A game with any
/// hint in it pays no lex (see [Lex.earn]); its kinds go on the [GameResult].
class GameHints {
  final _bought = <HintPurchase>[];

  List<HintPurchase> get bought => List.unmodifiable(_bought);
  bool get hinted => _bought.isNotEmpty;
  List<HintKind> get kinds => [for (final p in _bought) p.kind];
}

/// One line of the ledger: lex gained or lost (0 for a free hint) and why
/// (`earn:<achievement>:<level>`, `hint:<kind>`, `free:<kind>`,
/// `refund:<kind>`, `refund-free:<kind>`, `carry:<achievement>:<level>`, `grant`). Never a word or a guess.
class LexEntry {
  const LexEntry(this.at, this.delta, this.why, [this.lang = '']);
  final int at;
  final int delta;
  final String why;
  final String lang;

  List<Object> toJson() => [at, delta, why, lang];

  static LexEntry? fromJson(Object? j) {
    if (j is! List || j.length < 3) return null;
    final at = j[0], d = j[1], w = j[2];
    if (at is! int || d is! int || w is! String) return null;
    return LexEntry(
      at,
      d,
      w,
      j.length > 3 && j[3] is String ? j[3] as String : '',
    );
  }
}

/// What a finished game did to a streak that is owed lex: it [broke] it, or
/// raised it, to [mark] days for a daily streak (0 for the others).
typedef StreakMove = ({bool broke, int mark});

/// Lex paid by a later game for a streak level that the full balance left
/// unpaid: the achievement, the level it was for and what was paid now.
typedef LexCarry = ({String id, int level, int lex});

/// The unpaid lex of a streak level: how much, of which level, and the daily
/// streak it was last seen at.
typedef _Owed = ({int lex, int level, int mark});

/// The balance, the free hints and the ledger.
class Lex {
  Lex();

  int balance = 0;
  int freeHints = startingFreeHints;

  /// Whether the starting grant has been decided (once, ever).
  bool activated = false;

  /// Whether the player was a veteran at activation, so sees lex at once.
  bool veteran = false;

  final ledger = <LexEntry>[];

  /// What the last finished game paid for each achievement (by id): the lex
  /// its summary names. Empty when it paid nothing. Not kept between runs.
  final lastPaid = <String, int>{};

  /// Whether the last finished game paid nothing for it had a hint (the other
  /// reason an achievement pays none is that it was paid already that day).
  bool lastHinted = false;

  /// The achievements of the last finished game that paid nothing because the
  /// balance was full (by id).
  final lastFull = <String>{};

  /// For those of the last finished game that paid nothing for being paid
  /// already, the lex really paid for them today.
  final lastToday = <String, int>{};

  /// The streak lex the last finished game paid for levels reached before it.
  final lastCarried = <LexCarry>[];

  /// Streak lex not paid for a full balance, by `lang|id`: paid by the next
  /// games that raise that streak, until it breaks or the achievement is due
  /// another payout.
  final _owed = <String, _Owed>{};

  /// What is still owed for the streak [id] in [lang].
  int owed(String lang, String id) => _owed['$lang|$id']?.lex ?? 0;

  /// The day each achievement last paid, per language (`lang|id` -> `date|lex`,
  /// or just `date` from before the amount was kept): an achievement pays once
  /// a day in a language, up to the value of the highest level it reached that
  /// day.
  final _paid = <String, String>{};

  /// The lex [key] paid on [today]: 0 when it did not, null when it did and
  /// the amount was not kept (an old save).
  int? _paidToday(String key, String today) {
    final p = _paid[key];
    if (p == null) return 0;
    final parts = p.split('|');
    if (parts[0] != today) return 0;
    return parts.length > 1 ? int.tryParse(parts[1]) : null;
  }

  /// The lex really paid for [key] today: what was kept, or for a day kept
  /// before that was, [before].
  int _sumToday(String key, String today, int before) {
    final parts = _paid[key]?.split('|') ?? const <String>[];
    if (parts.length < 3 || parts[0] != today) return before;
    return int.tryParse(parts[2]) ?? before;
  }

  /// Adds up to [amount] to the balance, as far as [lexMaxBalance] allows, and
  /// returns what was added.
  int _credit(int amount) {
    final room = lexMaxBalance - balance;
    final got = amount < room ? amount : (room < 0 ? 0 : room);
    balance += got;
    return got;
  }

  void _log(int at, int delta, String why, [String lang = '']) {
    ledger.add(LexEntry(at, delta, why, lang));
    if (ledger.length > lexLedgerCap) {
      ledger.removeRange(0, ledger.length - lexLedgerCap);
    }
  }

  /// Gives the one-time starting grant of [grant] lex; false when it was done
  /// before. [veteran]: the player has history, so sees lex at once.
  bool activate(int grant, {required bool veteran, int? now}) {
    if (activated) return false;
    activated = true;
    this.veteran = veteran;
    final got = grant > 0 ? _credit(grant) : 0;
    if (got > 0) {
      _log(now ?? DateTime.now().millisecondsSinceEpoch, got, 'grant');
    }
    return true;
  }

  /// Gives [amount] lex for levels the games kept already earned (a rule
  /// changed, or achievements were added): once, when it is worked out.
  void backfill(int amount, {int? now}) {
    if (amount <= 0) return;
    final got = _credit(amount);
    if (got > 0) {
      _log(now ?? DateTime.now().millisecondsSinceEpoch, got, 'grant');
    }
  }

  /// Pays for the achievements a finished game of [lang] earned on [today]
  /// (local date, `2026-11-13`) and returns the lex paid. Only the highest
  /// level of each achievement pays, repeats pay in full, an achievement pays
  /// once a day per language (a higher level the same day pays the balance:
  /// its value less what the achievement paid that day), and a [hinted] game
  /// pays nothing (and uses up no day).
  ///
  /// A streak level ([Achievement.separate]) the full balance could not pay
  /// is owed: the next games that raise that streak pay it (as [moved] tells,
  /// given the daily streak it was last seen at), until the streak breaks or
  /// the same achievement is due another payout, which replaces it. A hinted
  /// game pays none of it. [mark] is the daily streak this game left.
  int earn(
    Iterable<Achievement> earned, {
    required String lang,
    required String today,
    required bool hinted,
    StreakMove? Function(Achievement a, int mark)? moved,
    int mark = 0,
    int? now,
  }) {
    lastCarried.clear();
    lastPaid.clear();
    lastFull.clear();
    lastToday.clear();
    lastHinted = hinted;
    var paid = 0;
    final at = now ?? DateTime.now().millisecondsSinceEpoch;
    // the achievements due a payout by this game
    final due = <String>{};
    // (a streak goes last: what the balance cannot take of it is not lost)
    final top = hinted ? const <Achievement>[] : topLevels(earned.toList());
    for (final a in [
      ...top.where((a) => !a.separate),
      ...top.where((a) => a.separate),
    ]) {
      final key = '$lang|${a.id}';
      final before = _paidToday(key, today);
      if (before == null) continue; // paid today, by an old save: as it was
      final value = lexValue(a);
      final sum = _sumToday(key, today, before);
      if (value <= before) {
        if (sum == 0) {
          lastFull.add(a.id);
        } else {
          lastToday[a.id] = sum;
        }
        continue;
      }
      // this payout replaces what was owed; one owed from earlier today is
      // still part of the day's value
      due.add(key);
      final old = _owed.remove(key);
      final want = value - before + (before > 0 ? old?.lex ?? 0 : 0);
      final got = _credit(want);
      _paid[key] = '$today|$value|${sum + got}';
      if (a.separate && want > got) {
        _owed[key] = (lex: want - got, level: a.level, mark: mark);
      }
      if (got == 0) {
        lastFull.add(a.id); // the balance is full: the day is used
        continue;
      }
      paid += got;
      lastPaid[a.id] = (lastPaid[a.id] ?? 0) + got;
      _log(at, got, 'earn:${a.id}:${a.level}', lang);
    }
    if (moved != null) {
      paid += _payOwed(due, lang, today, hinted, moved, at);
    }
    return paid;
  }

  /// Pays, or drops, what is owed to the streaks of [lang] this game moved,
  /// all but those in [due] (just replaced); returns the lex paid.
  int _payOwed(
    Set<String> due,
    String lang,
    String today,
    bool hinted,
    StreakMove? Function(Achievement a, int mark) moved,
    int at,
  ) {
    var paid = 0;
    for (final key in _owed.keys.toList()) {
      if (due.contains(key) || !key.startsWith('$lang|')) continue;
      final id = key.substring(lang.length + 1);
      final a = achievementById(id);
      final o = _owed[key]!;
      if (a == null || o.level >= a.count) {
        _owed.remove(key);
        continue;
      }
      final move = moved(a, o.mark);
      if (move == null) continue;
      if (move.broke) {
        _owed.remove(key);
        continue;
      }
      final got = hinted ? 0 : _credit(o.lex);
      if (got < o.lex) {
        _owed[key] = (lex: o.lex - got, level: o.level, mark: move.mark);
      } else {
        _owed.remove(key);
      }
      if (got == 0) continue;
      paid += got;
      lastCarried.add((id: id, level: o.level, lex: got));
      final kept = _paid[key]?.split('|');
      if (kept != null && kept.length > 2 && kept[0] == today) {
        final sum = (int.tryParse(kept[2]) ?? 0) + got;
        _paid[key] = '$today|${kept[1]}|$sum';
      }
      _log(at, got, 'carry:$id:${o.level}', lang);
    }
    return paid;
  }

  /// Whether [kind] can be taken now, with a free hint or with lex.
  bool canAfford(HintKind kind, {bool free = false}) =>
      free ? freeHints > 0 : balance >= kind.price;

  /// Takes a hint into [game] when the player has [guesses] guesses made;
  /// null (nothing changes) when they cannot pay.
  HintPurchase? spend(
    GameHints game,
    HintKind kind, {
    required int guesses,
    bool free = false,
    int? now,
  }) {
    if (!canAfford(kind, free: free)) return null;
    final at = now ?? DateTime.now().millisecondsSinceEpoch;
    if (free) {
      freeHints--;
      _log(at, 0, 'free:${kind.name}');
    } else {
      balance -= kind.price;
      _log(at, -kind.price, 'hint:${kind.name}');
    }
    final p = HintPurchase(kind, free, guesses);
    game._bought.add(p);
    return p;
  }

  /// Takes the [price] of reigniting a daily streak of [lang]; false (nothing
  /// changes) when the balance is short.
  bool spendReignite(int price, {String lang = '', int? now}) {
    if (balance < price) return false;
    balance -= price;
    _log(
      now ?? DateTime.now().millisecondsSinceEpoch,
      -price,
      'reignite',
      lang,
    );
    return true;
  }

  Map<String, dynamic> toJson() => {
    'balance': balance,
    'free': freeHints,
    'activated': activated,
    'veteran': veteran,
    'ledger': [for (final e in ledger) e.toJson()],
    'paid': _paid,
    'owed': {
      for (final e in _owed.entries)
        e.key: [e.value.lex, e.value.level, e.value.mark],
    },
  };

  /// The lex in [j]; what is not valid is left out rather than refusing the
  /// whole (a negative number, a bad line).
  static Lex fromJson(Object? j) {
    final l = Lex();
    if (j is! Map) return l;
    final b = j['balance'], f = j['free'];
    if (b is int && b >= 0) {
      l.balance = b > lexMaxBalance ? lexMaxBalance : b;
    }
    if (f is int && f >= 0) l.freeHints = f;
    l.activated = j['activated'] == true;
    l.veteran = j['veteran'] == true;
    final led = j['ledger'];
    if (led is List) {
      for (final x in led) {
        final e = LexEntry.fromJson(x);
        if (e != null) l.ledger.add(e);
      }
      if (l.ledger.length > lexLedgerCap) {
        l.ledger.removeRange(0, l.ledger.length - lexLedgerCap);
      }
    }
    final p = j['paid'];
    if (p is Map) {
      for (final e in p.entries) {
        if (e.key is String && e.value is String) {
          l._paid[e.key as String] = e.value as String;
        }
      }
    }
    final o = j['owed'];
    if (o is Map) {
      for (final e in o.entries) {
        final k = e.key, v = e.value;
        if (k is! String || v is! List || v.length < 3) continue;
        final n = v[0], level = v[1], mark = v[2];
        if (n is! int || n <= 0 || level is! int || level < 0) continue;
        l._owed[k] = (lex: n, level: level, mark: mark is int ? mark : 0);
      }
    }
    return l;
  }
}
