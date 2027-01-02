import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_log.dart';
import 'compare_section.dart' show CompareNumbers;
import 'custom_game.dart';
import 'daily.dart';
import 'history.dart';
import 'l10n/tr.dart';
import 'modes.dart';
import 'profile.dart';
import 'puzzle.dart' show puzzleBase;
import 'server_cache.dart';
import 'share_link.dart' show LinkSender, dailyGameKey;
import 'stats.dart' show StyleNumbers;
import 'store.dart';
import 'sync.dart';

/// The other players: friends, leaderboards and versus games, for a player who
/// signed in (server/src/players.js has the other side). The pages read what
/// the server answered last from here. Nothing of it is ever logged but the
/// kind of an error.

/// A player as others see them: the name, icon and colour of their profile
/// (never a photo, which stays on their phone).
class PlayerFace {
  const PlayerFace({
    this.id = '',
    this.name = '',
    this.icon = 'ghost',
    this.colour = 0,
    this.friend = false,
    this.you = false,
  });

  /// Reads what the server gives of a player: nothing across a block.
  factory PlayerFace.of(Object? j, {bool friend = false}) {
    if (j is! Map) return const PlayerFace();
    final name = j['name'], icon = j['icon'], colour = j['colour'];
    return PlayerFace(
      id: j['id'] is String ? j['id'] as String : '',
      name: name is String ? name : '',
      icon: icon is String ? icon : 'ghost',
      colour: colour is int ? colour : 0,
      friend: friend || j['friend'] == true,
      you: j['you'] == true,
    );
  }

  /// The ID the server gave them, unique among all players; '' when it is not
  /// told.
  final String id;

  /// '' for a player with no name, or whose name was taken down.
  final String name;
  final String icon;
  final int colour;
  final bool friend, you;

  bool get named => name.isNotEmpty;

  /// The name, or "ghost 1234" for a player without one; '' when not even the
  /// ID is told.
  String get shown => named || id.isEmpty ? name : ghostName(id);

  Profile get profile => Profile(name: name, icon: icon, bg: colour);

  /// What tells them from the others of a game: their ID, or when it is not
  /// told their place among the players ([no]).
  String senderId(int no) => id.isEmpty ? '?$no' : id;

  /// Them on the strip of a game not finished: with no guesses.
  LinkSender sender(int no) =>
      LinkSender(name: shown, id: senderId(no), colour: colour);
}

/// What a player with no name is called: "ghost" and four digits that stay the
/// same for their ID.
String ghostName(String id) {
  var h = 0;
  // (small enough to be the same on the web, where numbers are doubles)
  for (final c in id.codeUnits) {
    h = (h * 31 + c) % 1000003;
  }
  return tr.playersGhost('${h % 10000}'.padLeft(4, '0'));
}

/// An ID as it is shown.
String shownId(String id) => id.isEmpty ? '' : '#$id';

/// The time a leaderboard adds up.
enum BoardSpan {
  today(1),
  week(7),
  month(30);

  const BoardSpan(this.days);
  final int days;
}

/// One line of a leaderboard. Over one day [score] is of that daily; over more,
/// [solved] dailies and the [mean] score.
class BoardRow {
  const BoardRow({
    required this.player,
    required this.place,
    this.score,
    this.mean,
    this.solved = 0,
    this.skill,
    this.luck,
    this.risk,
    this.hinted = false,
    this.style,
  });
  final PlayerFace player;
  final int place;

  /// Their playstyle in the mode, or for a mode with none in the one they play
  /// the most; null for one who has not sent any.
  final StyleNumbers? style;

  /// The tries (in blitz the words solved); null when it was not solved.
  final int? score;
  final double? mean;
  final int solved;
  final double? skill, luck, risk;
  final bool hinted;
}

typedef PlayerBoard = ({int of, List<BoardRow> rows});

/// One of everyone: the score is the tries (in blitz the words solved), null
/// when not solved.
typedef EveryoneRow = ({int? score, double? skill, double? luck, double? risk});

/// The numbers of everyone else who played a daily, with no names.
class EveryoneNumbers {
  const EveryoneNumbers(this.rows);
  final List<EveryoneRow> rows;
}

/// A friend's game of a daily, or another player's of a versus: who, how it
/// went, and the guesses as a link would carry them.
class PlayerGame {
  const PlayerGame(this.face, this.numbers, this.sender);
  final PlayerFace face;
  final CompareNumbers numbers;
  final LinkSender sender;

  /// [no] tells apart those with no ID.
  static PlayerGame of(PlayerFace face, Map j, {int no = 0}) {
    final g = j['game'] is Map ? j['game'] as Map : const {};
    final sender = LinkSender.fromJson({
      'id': 'none', // (its own ID is longer than a link's: put in below)
      'n': face.shown,
      'c': face.colour,
      'g': g['g'] is List ? g['g'] : const [],
      'x': g['x'],
      'm': g['m'],
    })!;
    final score = j['score'] as int?;
    return PlayerGame(
      face,
      CompareNumbers(
        guesses: score ?? sender.guesses.length,
        solved: score != null,
        skill: _double(j['skill']),
        luck: _double(j['luck']),
        risk: _double(j['risk']),
        hinted: j['hinted'] == true,
      ),
      LinkSender(
        name: sender.name,
        id: face.senderId(no),
        colour: sender.colour,
        guesses: sender.guesses,
        hinted: sender.hinted,
        colours: sender.colours,
      ),
    );
  }
}

/// How a daily went for the others, for a player who finished it.
class Standing {
  const Standing({
    required this.place,
    required this.of,
    required this.everyone,
    required this.friends,
  });
  final int place, of;
  final EveryoneNumbers everyone;
  final List<PlayerGame> friends;

  static Standing read(Map j) => Standing(
    place: j['place'] as int,
    of: j['of'] as int,
    everyone: EveryoneNumbers([
      for (final r in j['everyone'] as List)
        (
          score: (r as List)[0] as int?,
          skill: _double(r[1]),
          luck: _double(r[2]),
          risk: _double(r[3]),
        ),
    ]),
    friends: [
      for (final f in j['friends'] as List)
        PlayerGame.of(PlayerFace.of((f as Map)['player'], friend: true), f),
    ],
  );
}

/// How a friend's day goes.
class Friend {
  const Friend({
    required this.face,
    this.done = 0,
    this.of = 0,
    this.streak = 0,
    this.wins = 0,
    this.ties = 0,
    this.losses = 0,
  });
  final PlayerFace face;

  /// The dailies done today, of those they played this week.
  final int done, of;
  final int streak;

  /// Your versus games with them, as you see them.
  final int wins, ties, losses;
}

/// The friends, and who is on the way to be one or not to be.
typedef Friends = ({
  List<Friend> friends,
  List<PlayerFace> requests,
  List<PlayerFace> asked,
  List<PlayerFace> blocked,
});

/// A daily a friend did on a day: how it went once you finished it too.
typedef FriendDaily = ({GameMode mode, bool seen, int? score, bool hinted});

/// One player of a versus game. [game] is there once you may see it.
class VersusPlayer {
  const VersusPlayer(this.face, {this.done = false, this.game, this.score});
  final PlayerFace face;
  final bool done;

  /// The tries, once you may see them; null when it was not solved.
  final int? score;
  final PlayerGame? game;
}

/// A versus game: the same word for everyone in it. Each plays it in their own
/// time, or, when it is [live], two play it at once.
class Versus {
  const Versus({
    required this.id,
    required this.lang,
    required this.mode,
    required this.players,
    required this.ends,
    this.starts,
    this.live = false,
    this.over = false,
    this.puzzle,
    this.isCustom = false,
    this.custom,
  });
  final String id, lang;

  /// Of a custom mode, the one whose boards it has.
  final GameMode mode;

  /// Whether it is of a mode a player made, which is in its [puzzle]: [custom],
  /// null for one you are not in yet.
  final bool isCustom;
  final CustomPuzzle? custom;

  /// The name the server knows a versus of a custom mode by.
  static const customName = 'custom';

  /// What its mode is called.
  String get label =>
      isCustom ? custom?.mode.name ?? tr.customTitle : mode.label;

  /// Whether it is a run of words, whose score is what the solved ones leave
  /// (see [CustomGame.score]).
  bool get run => custom?.mode.run ?? false;

  /// A score as it is shown: the guesses, or the words solved in a run.
  int shown(int score) => run ? CustomGame.runTop - score : score;

  /// You first, when you are in it.
  final List<VersusPlayer> players;
  final DateTime ends;

  /// When a live one started; null while it waits for both.
  final DateTime? starts;
  final bool live, over;

  /// The puzzle, as the query of its link; null for one you are not in.
  final String? puzzle;

  bool get joined => players.isNotEmpty && players.first.face.you;
  bool get done => joined && players.first.done;

  /// Whether it waits for you.
  bool get yours => joined && !over && !done;
  Iterable<VersusPlayer> get others => players.where((p) => !p.face.you);

  /// How [p] did, the best first: the fewest tries; one who did not solve it, or
  /// ran out of time, after all who did.
  int rank(VersusPlayer p) => p.done ? p.score ?? 1000 : 1000;

  int daysLeft(DateTime now) => (ends.difference(now).inHours / 24).ceil();

  /// Null for one this version cannot play (a mode it does not know).
  static Versus? read(Map j) {
    final isCustom = j['mode'] == customName;
    final custom = isCustom ? CustomPuzzle.parse(j['puzzle'] as String?) : null;
    if (isCustom && custom == null && j['puzzle'] != null) return null;
    final mode = isCustom
        ? [custom?.mode.boardMode ?? GameMode.classic]
        : GameMode.values.where((m) => m.name == j['mode']);
    if (mode.isEmpty) return null;
    DateTime at(Object? ms) => DateTime.fromMillisecondsSinceEpoch(ms as int);
    return Versus(
      id: j['id'] as String,
      lang: j['lang'] as String,
      mode: mode.single,
      ends: at(j['ends']),
      starts: j['starts'] == null ? null : at(j['starts']),
      live: j['live'] == true,
      over: j['over'] == true,
      puzzle: j['puzzle'] as String?,
      isCustom: isCustom,
      custom: custom,
      players: [
        for (final (no, p) in (j['players'] as List).cast<Map>().indexed)
          () {
            final face = PlayerFace.of(p['player']);
            return VersusPlayer(
              face,
              done: p['done'] == true,
              score: p['score'] as int?,
              game: p['game'] is Map ? PlayerGame.of(face, p, no: no) : null,
            );
          }(),
      ],
    );
  }
}

double? _double(Object? v) => v is num ? v.toDouble() : null;

/// How a finished game went, as the server keeps it.
Map<String, Object?> resultOf(
  GameRow g,
  List<GuessRow> rows, {
  Map<String, Object?> extra = const {},
}) {
  double? mean(Iterable<double> v) =>
      v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
  double? within(double? v, double low) => v?.clamp(low, 100);
  final words = [for (final r in rows) r.word];
  final blitz = g.mode == GameMode.blitz;
  final scored = !blitz && g.mode != GameMode.liar && rows.isNotEmpty;
  final solved = blitz ? blitzSolvedWords(g.answers, words, g.tries).length : 0;
  final guesses = {'g': words, ...extra};
  return {
    'score': blitz
        ? (solved == 0 ? null : solved)
        : g.won
        ? words.length
        : null,
    'skill': scored ? within(mean(rows.map((r) => r.skill)), 0) : null,
    'luck': scored && !g.largest
        ? within(mean(rows.map((r) => r.luck)), -100)
        : null,
    // (as gameTraits: a guess with one word left is not a gamble)
    'risk': scored && !g.mode.multi
        ? within(
            mean([
              for (final r in rows)
                if (r.before > 1) ?r.risk,
            ]),
            0,
          )
        : null,
    // (a very long run goes without its words)
    'game': jsonEncode(guesses).length > 3500 ? {'g': const []} : guesses,
  };
}

/// What asking the server came to, for the page that asked.
enum Asked {
  done,

  /// No connection, or no answer.
  offline,

  /// There is no such player or versus.
  gone,

  /// It is over.
  over,

  /// It has all the players it can.
  full,

  /// Too many friends, or too many versus games at once.
  tooMany,

  /// Not possible now: signed out, or a version too old.
  refused,
}

/// What is known of the other players, and the questions put to the server.
class Players extends ChangeNotifier {
  Players(this.sync, this.state) {
    sync.addListener(_synced);
    sync.onGame = (_) => unawaited(sendResults());
    // (the today tab counts who played from the games: one asked for between
    // the result and the games has the count without your own daily)
    sync.onDailiesSent = (langs) {
      for (final lang in langs) {
        cache.stale('day|$lang|');
      }
    };
  }

  final Sync sync;
  final AppState state;

  static const _key = 'players';

  /// The latest day a daily is still taken for (lateDays in the server).
  static const _lateDays = 2;

  SharedPreferences? _prefs;

  /// What the server answered last, so that it is not asked again too soon
  /// (stats.dart keeps its answers here too).
  final cache = ServerCache();

  // ---- what is kept on the device

  String? _account;
  String _id = '';

  /// The leaderboard's offer to add a name was closed.
  bool _offerClosed = false;

  /// The IDs of those whose friend request the player has seen or closed on the
  /// today tab.
  final _seen = <String>{};

  /// The profile the server was last sent, to send it again when it changes.
  String _profile = '';

  /// The dailies sent, of the last days.
  final _sent = <String>{};

  /// How versus games went that could not be sent yet, by their ID.
  final _unsent = <String, Map<String, Object?>>{};

  // ---- what the server answered last

  Friends? friends;
  List<Versus>? versus;
  final _standings = <String, Standing>{};

  /// What a game knows beside its history row (the tries after a hint, a blind
  /// game's colours), by its identity.
  final _extra = <String, Map<String, Object?>>{};

  bool get signedIn => sync.account != null;

  /// Your ID, or '' before the server gave it.
  String get id => _id;

  /// Whether the leaderboard asks a player with no name for one.
  bool get offersName => !_offerClosed && !state.profile.hasName;

  void closeNameOffer() {
    _offerClosed = true;
    _save();
    notifyListeners();
  }

  /// Who asked to be friends and is not seen yet: the today tab says so.
  List<PlayerFace> get newRequests => [
    for (final f in friends?.requests ?? const <PlayerFace>[])
      if (!_seen.contains(f.id)) f,
  ];

  /// The requests there are now are seen: only another one is new.
  void closeRequests() {
    if (newRequests.isEmpty) return;
    _seen.addAll([for (final f in friends!.requests) f.id]);
    _save();
    notifyListeners();
  }

  /// How the daily of this identity (dailyGameKey) went for the others.
  Standing? standing(String key) => _standings[key];

  /// The link that adds you as a friend, and that of a versus.
  String get friendLink => '$puzzleBase#/friend?id=$_id';
  static String versusLink(String id) => '$puzzleBase#/versus?id=$id';

  Future<void> start() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      final raw = _prefs?.getString(_key);
      if (raw != null) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        _account = j['account'] as String?;
        _id = j['id'] as String? ?? '';
        _offerClosed = j['noOffer'] == true;
        _seen.addAll((j['seen'] as List? ?? const []).cast<String>());
        _profile = j['profile'] as String? ?? '';
        _sent.addAll((j['sent'] as List? ?? const []).cast<String>());
        (j['unsent'] as Map? ?? const {}).forEach(
          (id, r) => _unsent['$id'] = (r as Map).cast<String, Object?>(),
        );
      }
    } catch (e) {
      appLog.w('players', 'what was kept could not be read: ${e.runtimeType}');
    }
    await cache.start();
    _synced();
  }

  void _save() {
    try {
      final oldest = dailyShift(dailyDate(), -_lateDays - 2);
      _sent.removeWhere((k) => k.split('|').last.compareTo(oldest) < 0);
      unawaited(
        _prefs?.setString(
          _key,
          jsonEncode({
            'account': _account,
            'id': _id,
            if (_offerClosed) 'noOffer': true,
            if (_seen.isNotEmpty) 'seen': _seen.toList(),
            'profile': _profile,
            'sent': _sent.toList(),
            'unsent': _unsent,
          }),
        ),
      );
    } catch (e) {
      appLog.w('players', 'could not be kept: ${e.runtimeType}');
    }
  }

  /// Someone signed in or out: nothing of one account is shown to another.
  void _synced() {
    final account = sync.account;
    if (account == _shown) return;
    _shown = account;
    // (signed out by the server: the same player may sign in again; but not
    // when the account was deleted, or the device handed on)
    if (account != null ? account != _account : !sync.joined) {
      _account = account;
      _id = '';
      _offerClosed = false;
      _profile = '';
      _seen.clear();
      _sent.clear();
      _unsent.clear();
      _save();
    }
    cache.account(account);
    friends = null;
    versus = null;
    _standings.clear();
    _standingAt.clear();
    // (what was on its way is of the account before)
    _sending = null;
    _sendAfter = null;
    _catching = null;
    _going.clear();
    _friendsAsked = null;
    _versusAsked = null;
    _standingAsked.clear();
    notifyListeners();
    if (account != null) unawaited(catchUp());
  }

  /// The account what is known now is of.
  String? _shown;

  /// Sends what waits, and looks at who and what waits for the player.
  /// The app coming back calls this, so what had no answer is asked for again
  /// at the next look: the connection may be back.
  Future<void> catchUp() {
    cache.retry();
    if (_catching case final run?) return run;
    late final Future<void> mine;
    // (one of the account before, still on its way, clears only itself)
    mine = _catchUp().whenComplete(() {
      if (identical(_catching, mine)) _catching = null;
    });
    return _catching = mine;
  }

  Future<void>? _catching;

  Future<void> _catchUp() async {
    final whose = _shown;
    await sendResults();
    if (!signedIn || whose != _shown) return;
    if (_id.isEmpty && cache.due(_meKey, Fresh.friends)) {
      // (one who only syncs has no ID: asked once in a while, not each time
      // the app comes back)
      final account = _shown;
      final asked = await _try('the name', _learnProfile);
      if (asked == Asked.done && account == _shown) cache.put(_meKey, const {});
    }
    if (!signedIn || !state.stepOpen('friends')) return;
    // (what was asked a moment ago is not asked again: coming back to the app
    // happens all the time)
    final account = _shown;
    if (cache.due(_friendsKey, Fresh.friends)) {
      await _try('friends', _readFriends);
    } else if (friends == null) {
      await _try('friends', () async => _takeFriends(cache.read(_friendsKey)!));
    }
    if (account != _shown) return;
    if (cache.due(_versusKey, Fresh.versus)) {
      await loadVersus();
    } else if (versus == null) {
      await _try('versus', () async => _takeVersus(cache.read(_versusKey)!));
    }
  }

  static String get _friendsKey => _friendsOn(dailyDate());
  static String _friendsOn(String day) => 'friends|$day';
  static const _versusKey = 'versus';
  static const _meKey = 'me';

  /// Runs [what] and says how it ended. Never throws.
  Future<Asked> _try(String what, Future<void> Function() run) async {
    try {
      await run();
      notifyListeners();
      return Asked.done;
    } on ServerRefused catch (e) {
      appLog.w('players', '$what refused: ${e.status} ${e.code}');
      return switch (e.code) {
        'no_player' || 'no_request' || 'no_versus' || 'yourself' => Asked.gone,
        'over' => Asked.over,
        'full' => Asked.full,
        'too_many' => Asked.tooMany,
        _ => e.status >= 500 ? Asked.offline : Asked.refused,
      };
    } catch (e) {
      appLog.w('players', '$what failed: ${e.runtimeType}');
      return Asked.offline;
    }
  }

  // ---- your profile, as others see it

  /// Sends the name, icon and colour when the server does not have them as they
  /// are. Only what shares something with others calls this, so a player who
  /// only syncs gives no name.
  Future<void> _introduce() async {
    if (_id.isEmpty) await _learnProfile();
    final p = state.profile;
    final body = {
      'name': p.hasName ? p.name : '',
      'icon': p.icon,
      'colour': p.bg,
      // (a server from before every name showed asks for it)
      'named': true,
    };
    final text = jsonEncode(body);
    if (text != _profile || _id.isEmpty) {
      final a = await sync.ask('PUT', 'player', body: body);
      _id = a['id'] as String;
      // (your line on every leaderboard has the name and icon as they were)
      if (_profile.isNotEmpty && text != _profile) cache.stale('board|');
      _profile = text;
    }
    _save();
  }

  /// Gets what the account has, and gives nothing. The name and the icon given
  /// on another device stand on one that has no name yet.
  Future<void> _learnProfile() async {
    final account = _shown;
    final a = await sync.ask('GET', 'player');
    if (account != _shown) return;
    final there = Profile.fromJson({
      'name': a['name'],
      'icon': a['icon'],
      'bg': a['colour'],
      'photo': state.profile.photo,
    });
    if (there.hasName && !state.profile.hasName) state.setProfile(there);
  }

  /// Gets the ID, and sends the profile.
  Future<Asked> loadMe() => _try('the profile', _introduce);

  /// Sends the profile again after it was changed.
  Future<void> profileChanged() async {
    if (signedIn && _id.isNotEmpty) await _try('the profile', _introduce);
  }

  // ---- dailies

  /// Keeps what the history does not know of a game, until it is sent.
  void note(String key, Map<String, Object?> extra) {
    if (extra.isEmpty) return;
    _extra[key] = extra;
  }

  Future<void>? _sending;
  var _more = false;

  /// No result is sent before this: the server said "not now".
  DateTime? _sendAfter;
  static const _pause = Duration(minutes: 5);

  /// Sends a result with [ask]. One refused because this version is too old
  /// (426) or too much was asked (429) stays unsent, and all of them wait.
  Future<Map> _result(Future<Map> Function() ask) async {
    final account = _shown;
    try {
      final answer = await ask();
      if (account == _shown) _sendAfter = null;
      return answer;
    } on ServerRefused catch (e) {
      if (account == _shown) {
        final later = e.status == 426 || e.status == 429;
        if (later) appLog.w('players', 'results wait: ${e.status}');
        _sendAfter = later ? ServerCache.now().add(_pause) : null;
      }
      rethrow;
    }
  }

  bool get _sendsLater =>
      _sendAfter != null && ServerCache.now().isBefore(_sendAfter!);

  /// Sends the dailies of the last days that the server does not have. What
  /// comes back is how each went for the others.
  Future<void> sendResults() {
    if (!signedIn || (state.history.games.isEmpty && _unsent.isEmpty)) {
      return Future.value();
    }
    if (_sending case final run?) {
      _more = true;
      return run;
    }
    final account = _shown;
    return _sending = () async {
      try {
        do {
          _more = false;
          await _sendOnce(account);
        } while (_more && account == _shown);
      } finally {
        if (account == _shown) _sending = null;
      }
    }();
  }

  Future<void> _sendOnce(String? account) async {
    if (_sendsLater) return;
    for (final id in List.of(_unsent.keys)) {
      if (await _sendVersus(id) == Asked.offline || _sendsLater) return;
    }
    final oldest = dailyShift(dailyDate(), -_lateDays);
    for (final g in List.of(state.history.games.reversed)) {
      if (!g.countsAsDaily || g.daily.compareTo(oldest) < 0) continue;
      final key = dailyGameKey(g.lang, g.mode, g.daily);
      if (_sent.contains(key)) continue;
      if (account != _shown) return;
      final asked = await _try('a daily', () async {
        final a = await _result(() async {
          await _introduce();
          return sync.ask(
            'POST',
            'results',
            body: {
              'lang': g.lang,
              'mode': g.mode.name,
              'day': g.daily,
              'hinted': g.hinted,
              ...resultOf(
                g,
                state.history.guessesOf(g.id),
                extra: _extra[key] ?? const {},
              ),
            },
          );
        });
        if (account != _shown) return;
        _standings[key] = Standing.read(a);
        _standingAt[key] = ServerCache.now();
        // (you are on its leaderboards now, and in the today tab's count: they
        // are asked for again at the next look)
        for (final kind in ['board', 'group']) {
          cache.stale('$kind|${g.lang}|${g.mode.name}|');
        }
        cache.stale('day|${g.lang}|');
      });
      if (asked == Asked.offline || account != _shown || _sendsLater) return;
      // (one that is refused for what it is would be again)
      _extra.remove(key);
      _sent.add(key);
      _save();
    }
  }

  /// Asks how a daily finished here went for the others by now.
  Future<void> loadStanding(String lang, GameMode mode, String date) async {
    if (!signedIn || date.isEmpty) return;
    await sendResults();
    // (sending it answered this, and so did asking a moment ago)
    final key = dailyGameKey(lang, mode, date);
    if (_standingAt[key] case final at?
        when ServerCache.now().isBefore(at.add(Fresh.board))) {
      return;
    }
    final account = _shown;
    await (_standingAsked[key] ??= _try('how a daily went', () async {
      final a = await sync.ask(
        'GET',
        'results',
        query: {'lang': lang, 'mode': mode.name, 'day': date},
      );
      if (account != _shown) return;
      _standings[key] = Standing.read(a);
      _standingAt[key] = ServerCache.now();
    }).whenComplete(() => _standingAsked.remove(key)));
  }

  /// When each standing was answered, and those on their way.
  final _standingAt = <String, DateTime>{};
  final _standingAsked = <String, Future<Asked>>{};

  /// Whether the daily of [date] was finished on this device, or on another
  /// one whose games were fetched: the server gives today's leaderboard only
  /// to who finished it, so it is not asked before.
  bool finishedHere(String lang, GameMode mode, String date) =>
      state.history.games.any(
        (g) =>
            g.countsAsDaily &&
            g.lang == lang &&
            g.mode == mode &&
            g.daily == date,
      );

  /// The leaderboards of all the spans are one answer.
  static String _boardKey(String lang, GameMode mode) =>
      'board|$lang|${mode.name}|${dailyDate()}';

  static PlayerBoard? _boardOf(Map? all, BoardSpan span) {
    try {
      final a = (all?['boards'] as Map?)?['${span.days}'] as Map?;
      if (a == null) return null;
      final players = (all!['players'] as List).cast<Map>();
      return (
        of: a['of'] as int,
        rows: [
          for (final r in [
            for (final r in (a['rows'] as List).cast<Map>())
              // (each player is sent once, and a line says which one it is)
              if (r['who'] case final int i) {...r, ...players[i]} else r,
          ])
            BoardRow(
              player: PlayerFace.of(r['player']),
              place: r['place'] as int,
              score: r['score'] as int?,
              mean: _double(r['mean']),
              solved: r['solved'] as int? ?? 0,
              skill: _double(r['skill']),
              luck: _double(r['luck']),
              risk: _double(r['risk']),
              hinted: r['hinted'] == true,
              style: StyleNumbers.read(r['style']),
            ),
        ],
      );
    } catch (e) {
      appLog.w('players', 'a leaderboard could not be read: ${e.runtimeType}');
      return null;
    }
  }

  /// The leaderboard as it was answered last, to show while it is asked for.
  /// (Today's comes with the others when another device finished the daily: it
  /// is not shown before its game is here too.)
  PlayerBoard? boardKept(String lang, GameMode mode, BoardSpan span) =>
      signedIn &&
          (span != BoardSpan.today || finishedHere(lang, mode, dailyDate()))
      ? _boardOf(cache.read(_boardKey(lang, mode)), span)
      : null;

  /// A leaderboard; null with the reason when there is none to show. Of today,
  /// one that you have not finished is [Asked.refused]. The server is asked for
  /// all the spans at once, and only when the last answer is older than
  /// [Fresh.board] (to show 7 or 30 days: [Fresh.boardDays]), or after something
  /// of yours on it changed.
  Future<(Asked, PlayerBoard?)> board(
    String lang,
    GameMode mode,
    BoardSpan span,
  ) async {
    if (!signedIn) return (Asked.refused, null);
    final today = span == BoardSpan.today;
    bool finished() => finishedHere(lang, mode, dailyDate());
    if (today && !finished()) return (Asked.refused, null);
    await sendResults();
    final key = _boardKey(lang, mode);
    // (an answer from before the daily was finished, here or on another device,
    // is without today's)
    final before = finished() && cache.read(key)?['finished'] == false;
    final (served, error) = await cache.load(
      key,
      before
          ? Duration.zero
          : today
          ? Fresh.board
          : Fresh.boardDays,
      () async {
        final done = finished();
        return {...await _askBoards(lang, mode, today: done), 'finished': done};
      },
    );
    if (served == Served.refused) return (Asked.refused, null);
    // (with no answer the last one stays on show)
    final kept = cache.read(key);
    final board = _boardOf(kept, span);
    if (board != null) return (Asked.done, board);
    // (the server does not have your result of today)
    if (today && error == null && kept?['finished'] == true) {
      return (Asked.refused, null);
    }
    return (
      error is ServerRefused && error.status < 500
          ? Asked.refused
          : Asked.offline,
      null,
    );
  }

  /// Asks for the leaderboards of all the spans. A server from before it gave
  /// them together refuses that, and is asked for each by itself.
  Future<Map> _askBoards(
    String lang,
    GameMode mode, {
    required bool today,
  }) async {
    final query = {'lang': lang, 'mode': mode.name, 'day': dailyDate()};
    try {
      return await sync.ask('GET', 'board', query: query);
    } on ServerRefused catch (e) {
      if (e.code != 'bad_days') rethrow;
      appLog.w('players', 'leaderboards one by one: ${e.runtimeType}');
    }
    Future<Map?> one(BoardSpan span) async {
      try {
        return await sync.ask(
          'GET',
          'board',
          query: {...query, 'days': '${span.days}'},
        );
      } on ServerRefused catch (e) {
        if (e.code != 'not_finished') rethrow;
        appLog.w('players', 'no leaderboard of today: ${e.runtimeType}');
        return null;
      }
    }

    return {
      'players': const <Map>[],
      'boards': {
        for (final span in BoardSpan.values)
          if (today || span != BoardSpan.today) '${span.days}': await one(span),
      },
    };
  }

  // ---- friends

  Future<Asked>? _friendsAsked;

  /// Asks for the friends now, once for all who ask meanwhile.
  Future<Asked> loadFriends() => _friendsAsked ??= _try('friends', () async {
    await _introduce();
    await _readFriends();
  }).whenComplete(() => _friendsAsked = null);

  Future<void> _readFriends() async {
    final account = _shown;
    final a = await sync.ask('GET', 'friends', query: {'day': dailyDate()});
    if (account != _shown) return;
    _takeFriends(a);
    cache.put(_friendsKey, a);
  }

  /// Who is a friend (or blocked) changes the leaderboards and every count of
  /// friends: all of them are asked for at the next look.
  void _friendsChanged() {
    for (final kind in ['board', 'group', 'day', 'medals', 'styles', 'trend']) {
      cache.stale('$kind|');
    }
  }

  static Set<String> _among(Friends f) => {
    for (final x in f.friends) 'f${x.face.id}',
    for (final x in f.blocked) 'b${x.id}',
  };

  /// Who was a friend or blocked when the app was last open, as what is kept of
  /// the leaderboards has it; null when it is not known.
  Set<String>? _amongKept() {
    try {
      final a =
          cache.read(_friendsKey) ??
          cache.read(_friendsOn(dailyShift(dailyDate(), -1)));
      if (a == null) return null;
      return {
        for (final x in a['friends'] as List) 'f${(x as Map)['id']}',
        for (final x in a['blocked'] as List) 'b${(x as Map)['id']}',
      };
    } catch (e) {
      appLog.w('players', 'the friends kept are unreadable: ${e.runtimeType}');
      return null;
    }
  }

  void _takeFriends(Map a) {
    List<PlayerFace> faces(String k) => [
      for (final p in a[k] as List) PlayerFace.of(p),
    ];
    final was = friends == null ? _amongKept() : _among(friends!);
    friends = (
      friends: [
        for (final f in (a['friends'] as List).cast<Map>())
          Friend(
            face: PlayerFace.of(f, friend: true),
            done: f['done'] as int,
            of: f['plays'] as int,
            streak: f['streak'] as int,
            wins: f['wins'] as int,
            ties: f['ties'] as int,
            losses: f['losses'] as int,
          ),
      ],
      requests: faces('requests'),
      asked: faces('asked'),
      blocked: faces('blocked'),
    );
    // (one who accepted, left or blocked from their side)
    if (was != null) {
      final are = _among(friends!);
      if (are.length != was.length || !are.containsAll(was)) _friendsChanged();
    }
    // (one answered or taken back is new when they ask again)
    final waiting = {for (final f in friends!.requests) f.id};
    if (_seen.any((id) => !waiting.contains(id))) {
      _seen.retainAll(waiting);
      _save();
    }
  }

  /// Players by the start of a name, or by an ID.
  Future<(Asked, List<PlayerFace>)> find(String text) async {
    var found = const <PlayerFace>[];
    final asked = await _try('the search', () async {
      final a = await sync.ask('GET', 'players', query: {'q': text});
      found = [for (final p in a['players'] as List) PlayerFace.of(p)];
    });
    return (asked, found);
  }

  Future<Asked> _friend(String method, String path, String id) =>
      _try('a friend', () async {
        await _introduce();
        await sync.ask(method, path, body: {'id': id});
        _friendsChanged();
        await _readFriends();
      });

  Future<Asked> askFriend(String id) => _friend('POST', 'friends', id);
  Future<Asked> acceptFriend(String id) =>
      _friend('POST', 'friends/accept', id);
  Future<Asked> blockPlayer(String id) => _friend('POST', 'friends/block', id);

  /// Ends it, turns a request down, takes yours back, or unblocks.
  Future<Asked> removeFriend(String id) => _friend('DELETE', 'friends', id);

  /// A friend's dailies of today in [lang]; null when they could not be asked.
  Future<List<FriendDaily>?> friendDay(String id, String lang) async {
    List<FriendDaily>? out;
    await _try("a friend's day", () async {
      final a = await sync.ask(
        'GET',
        'friends/day',
        query: {'id': id, 'lang': lang, 'day': dailyDate()},
      );
      out = [
        for (final d in (a['dailies'] as List).cast<Map>())
          for (final m in GameMode.values)
            if (m.name == d['mode'])
              (
                mode: m,
                seen: d.containsKey('hinted'),
                score: d['score'] as int?,
                hinted: d['hinted'] == true,
              ),
      ];
    });
    return out;
  }

  // ---- versus

  Future<Asked>? _versusAsked;

  /// Asks for the versus games now, once for all who ask meanwhile.
  Future<Asked> loadVersus() => _versusAsked ??= _try('versus', () async {
    final account = _shown, changes = _versusChanges;
    final a = await sync.ask('GET', 'versus');
    if (account != _shown) return;
    _takeVersus(a);
    // (one from before a change is asked for again at the next look)
    if (changes == _versusChanges) cache.put(_versusKey, a);
  }).whenComplete(() => _versusAsked = null);

  void _takeVersus(Map a) {
    versus = [
      for (final v in (a['versus'] as List).cast<Map>()) ?Versus.read(v),
    ];
  }

  /// One versus, looked at or joined.
  Future<(Asked, Versus?)> openVersus(String id, {bool join = false}) =>
      _versus(() async {
        if (join) await _introduce();
        return join
            ? await sync.ask('POST', 'versus/join', body: {'id': id})
            : await sync.ask('GET', 'versus', query: {'id': id});
      });

  Future<(Asked, Versus?)> newVersus({
    required String lang,
    required String mode,
    required String puzzle,
    required List<String> with_,
    required bool live,
  }) => _versus(() async {
    await _introduce();
    return sync.ask(
      'POST',
      'versus',
      body: {
        'lang': lang,
        'mode': mode,
        'puzzle': puzzle,
        'with': with_,
        'live': live,
      },
    );
  });

  /// Sends how a versus went, now or when there is a connection again. The first
  /// one the server gets counts.
  Future<Asked> finishVersus(String id, Map<String, Object?> result) {
    _unsent[id] = result;
    _save();
    return _sendVersus(id);
  }

  /// The results on their way, each asked for once at a time.
  final _going = <String, Future<Asked>>{};

  Future<Asked> _sendVersus(String id) =>
      _going[id] ??= _sendResult(id).whenComplete(() {
        // (not returned: it would wait for itself)
        _going.remove(id);
      });

  Future<Asked> _sendResult(String id) async {
    final (asked, _) = await _versus(
      () => _result(
        () => sync.ask(
          'POST',
          'versus/result',
          body: {'id': id, ...?_unsent[id]},
        ),
      ),
    );
    if (asked != Asked.offline && !_sendsLater) {
      _unsent.remove(id);
      _save();
    }
    return asked;
  }

  /// The list of versus games kept is not as the server has it any more: it is
  /// asked for again at the next look, and after a restart.
  void _versusChanged() {
    _versusChanges++;
    cache.stale(_versusKey);
  }

  var _versusChanges = 0;

  /// A versus as the server answered it last.
  Versus? versusOf(String id) => versus?.where((v) => v.id == id).firstOrNull;

  Future<Asked> leaveVersus(String id) async {
    final asked = await _try('leaving a versus', () async {
      await sync.ask('DELETE', 'versus', body: {'id': id});
      versus = [...?versus?.where((v) => v.id != id)];
    });
    // (one that is gone or over is not as the list has it either)
    if (asked != Asked.offline) _versusChanged();
    return asked;
  }

  Future<(Asked, Versus?)> _versus(Future<Map> Function() run) async {
    Versus? got;
    final asked = await _try('a versus', () async {
      got = Versus.read(await run());
      if (got case final v? when v.joined) {
        versus = [v, ...?versus?.where((o) => o.id != v.id)];
      }
    });
    // (yours changed, or was refused as gone, over or full; one of others that
    // was only looked at changes nothing)
    if (asked != Asked.offline && (got?.joined ?? true)) _versusChanged();
    // (a mode of a newer version)
    return (asked == Asked.done && got == null ? Asked.refused : asked, got);
  }

  @override
  void dispose() {
    sync.removeListener(_synced);
    super.dispose();
  }
}
