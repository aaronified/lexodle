import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_log.dart';
import 'daily.dart';
import 'modes.dart';
import 'players.dart';
import 'playstyle.dart';
import 'server_cache.dart';
import 'store.dart';
import 'sync.dart';

/// The combined numbers of a player's friends and of everyone, for a player who
/// signed in (server/src/stats.js has the other side). Never one person's, but
/// for a playstyle, which a tap on a line of a leaderboard opens. The server
/// leaves out a group too small to hide the one in it. Nothing here is ever
/// logged but the kind of an error.

/// What a group's results of a daily, or of some days of one mode, add up to.
class GroupNumbers {
  const GroupNumbers({
    required this.players,
    required this.played,
    required this.solved,
    this.mean,
    this.skill,
    this.luck,
    this.risk,
    this.scores = const {},
  });

  /// The players in it, the results they have, and how many of those are solved.
  final int players, played, solved;

  /// The mean tries of the solved ones (in blitz: the words).
  final double? mean;
  final double? skill, luck, risk;

  /// How many results ended on each score; the key null is not solved.
  final Map<int?, int> scores;

  double get share => played == 0 ? 0 : solved / played;

  static GroupNumbers? read(Object? j) => j is! Map
      ? null
      : GroupNumbers(
          players: j['players'] as int,
          played: j['played'] as int,
          solved: j['solved'] as int,
          mean: _double(j['mean']),
          skill: _double(j['skill']),
          luck: _double(j['luck']),
          risk: _double(j['risk']),
          scores: {
            for (final s in (j['scores'] as List).cast<List>())
              s[0] as int?: s[1] as int,
          },
        );
}

/// The friends' and everyone's; null for one with too few players.
class Groups<T> {
  const Groups({this.friends, this.everyone});
  final T? friends, everyone;
  bool get isEmpty => friends == null && everyone == null;

  static Groups<T> read<T>(Map j, T? Function(Object? group) of) =>
      Groups(friends: of(j['friends']), everyone: of(j['everyone']));
}

/// How the dailies of a day stand in one language: how many played at all
/// ([players], null with too few), and of each daily the friends who finished it
/// and everyone who did (null with too few players).
class DayDone {
  const DayDone({this.players, this.dailies = const {}});
  final int? players;
  final Map<GameMode, ({int friends, int? done})> dailies;

  int friends(GameMode m) => dailies[m]?.friends ?? 0;

  /// The share of today's players who finished [m]; null when it is not told.
  double? share(GameMode m) => switch (players) {
    null || 0 => null,
    final n => (dailies[m]?.done ?? 0) / n,
  };
}

/// A group in one period of the history's plot: the mean of what each of its
/// players had.
class TrendNumbers {
  const TrendNumbers({
    required this.players,
    required this.games,
    this.skill,
    this.luck,
    this.risk,
  });
  final int players;
  final double games;
  final double? skill, luck, risk;
}

/// A playstyle as another player sees it: whole numbers and no name.
class StyleNumbers {
  const StyleNumbers({
    required this.mode,
    this.style,
    this.games = 0,
    this.skill,
    this.luck,
    this.risk,
    this.habits = const {},
  });
  final GameMode mode;

  /// Null while it is not rated.
  final Playstyle? style;
  final int games;
  final double? skill, luck, risk;

  /// The share of each habit, 0 to 100.
  final Map<Behaviour, double> habits;

  /// Null for nothing, or for a mode only a newer version has.
  static StyleNumbers? read(Object? j) {
    if (j is! Map) return null;
    final mode = GameMode.values.where((m) => m.name == j['mode']).firstOrNull;
    if (mode == null) return null;
    final habits = j['habits'];
    return StyleNumbers(
      mode: mode,
      style: playstyleById(j['style'] as String?),
      games: j['games'] as int? ?? 0,
      skill: _double(j['skill']),
      luck: _double(j['luck']),
      risk: _double(j['risk']),
      habits: {
        if (habits is Map)
          for (final b in Behaviour.values) b: _double(habits[b.label]) ?? 0,
      },
    );
  }
}

/// How many have each level of each achievement of a language, of who played it
/// in the last 30 days ([players], null with too few of them).
class MedalShare {
  const MedalShare(this.players, this._have);
  final int? players;
  final Map<String, (int, int?)> _have;

  /// The name of a level of the achievement [id], the first being 0.
  static String level(String id, int level) => '${id}_${level + 1}';

  int friends(String id, int at) => _have[level(id, at)]?.$1 ?? 0;
  double? share(String id, int at) => switch (players) {
    null || 0 => null,
    final n => (_have[level(id, at)]?.$2 ?? 0) / n,
  };
}

double? _double(Object? v) => v is num ? v.toDouble() : null;

/// What is known of these numbers, and the questions put to the server. Every
/// getter is null when it is not known: signed out, no connection, or not asked
/// yet. The pages then leave the numbers out.
class SocialStats extends ChangeNotifier {
  SocialStats(this.sync, this.state, this.players) {
    sync.addListener(_synced);
  }

  final Sync sync;
  final AppState state;
  final Players players;

  static const _key = 'stats';

  SharedPreferences? _prefs;

  /// The answers are kept in the cache of [players], as the server gave them;
  /// here is what each was read as, with the answer it was read from.
  final _known = <String, (Map, Object?)>{};

  /// The account that all of this is of, and that [_sent] was sent for.
  String? _account, _sentFor;

  /// The playstyles and achievements sent last, to send only what changed, and
  /// when each playstyle was.
  final _sent = <String, String>{};
  final _sentAt = <String, int>{};
  DateTime? _looked;

  Future<void> start() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      if (_prefs?.getString(_key) case final raw?) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        _sentFor = j['account'] as String?;
        _sent.addAll((j['sent'] as Map).cast<String, String>());
        _sentAt.addAll((j['at'] as Map? ?? const {}).cast<String, int>());
      }
    } catch (e) {
      appLog.w('stats', 'what was kept could not be read: ${e.runtimeType}');
    }
    _synced();
  }

  void _synced() {
    final account = sync.account;
    if (account != _account) {
      _account = account;
      _known.clear();
      _looked = null;
      notifyListeners();
    }
    if (account != null &&
        sync.status == SyncStatus.synced &&
        sync.last != _looked) {
      _looked = sync.last;
      // (a daily just sent makes the today tab's count due: see players.dart)
      notifyListeners();
      unawaited(share());
    }
  }

  /// What [key] was answered last, read with [read]; null when it is not known
  /// or cannot be read.
  T? _read<T>(String key, T Function(Map j) read) {
    if (_account == null) return null;
    final answer = players.cache.read(key);
    if (answer == null) return null;
    if (_known[key] case (final from, final T? got)
        when identical(from, answer)) {
      return got;
    }
    T? got;
    try {
      got = read(answer);
    } catch (e) {
      appLog.w('stats', 'an answer could not be read: ${e.runtimeType}');
    }
    _known[key] = (answer, got);
    return got;
  }

  /// Asks for [key] unless its answer is younger than [window]. Never throws:
  /// with no answer the last one stays.
  Future<void> _load(
    String key,
    String path,
    Map<String, String> query,
    Duration window, {
    Future<void> Function()? first,
  }) async {
    if (_account == null) return;
    // (before it is asked for: what it sends makes an answer on its way old)
    if (players.cache.due(key, window)) await first?.call();
    final (served, _) = await players.cache.load(
      key,
      window,
      () => sync.ask('GET', path, query: query),
    );
    if (served == Served.got) notifyListeners();
  }

  /// Whether there are friends to count: with none only everyone shows.
  bool get hasFriends => players.friends?.friends.isNotEmpty ?? false;

  // ---- the today tab

  static String _dayKey(String lang) => 'day|$lang|${dailyDate()}';

  DayDone? day(String lang) => _read(
    _dayKey(lang),
    (j) => DayDone(
      players: j['players'] as int?,
      dailies: {
        for (final m in GameMode.values)
          if ((j['dailies'] as Map)[m.name] case final Map d)
            m: (friends: d['friends'] as int, done: d['done'] as int?),
      },
    ),
  );

  Future<void> loadDay(String lang) => _load(_dayKey(lang), 'today', {
    'lang': lang,
    'day': dailyDate(),
  }, Fresh.today);

  // ---- a daily, or a leaderboard

  static String _groupKey(String lang, GameMode mode, String date, int days) =>
      'group|$lang|${mode.name}|$date|$days';

  /// The results of a daily, or of the last [days] up to it.
  Groups<GroupNumbers>? group(
    String lang,
    GameMode mode,
    String date, {
    int days = 1,
  }) => _read(
    _groupKey(lang, mode, date, days),
    (j) => Groups.read(j, GroupNumbers.read),
  );

  Future<void> loadGroup(
    String lang,
    GameMode mode,
    String date, {
    int days = 1,
  }) => _load(
    _groupKey(lang, mode, date, days),
    'stats',
    {'lang': lang, 'mode': mode.name, 'day': date, 'days': '$days'},
    // (as long as the leaderboard it goes with)
    days == 1 ? Fresh.board : Fresh.boardDays,
    // (yours is one of them)
    first: players.sendResults,
  );

  // ---- the history's plot

  static String _trendKey(List<String> from, String? lang, GameMode? mode) =>
      'trend|${lang ?? ''}|${mode?.name ?? ''}|${from.join(',')}|${dailyDate()}';

  /// For the periods that start on the days [from], one number each.
  Groups<List<TrendNumbers?>>? trend(
    List<String> from, {
    String? lang,
    GameMode? mode,
  }) => _read(
    _trendKey(from, lang, mode),
    (j) => Groups.read(j, (g) {
      final all = [
        for (final p in g as List)
          p is! Map
              ? null
              : TrendNumbers(
                  players: p['players'] as int,
                  games: _double(p['games']) ?? 0,
                  skill: _double(p['skill']),
                  luck: _double(p['luck']),
                  risk: _double(p['risk']),
                ),
      ];
      return all.every((p) => p == null) ? null : all;
    }),
  );

  Future<void> loadTrend(List<String> from, {String? lang, GameMode? mode}) =>
      _load(_trendKey(from, lang, mode), 'trends', {
        'from': from.join(','),
        'day': dailyDate(),
        'lang': ?lang,
        'mode': ?mode?.name,
      }, Fresh.slow);

  // ---- playstyles

  static String _shareKey(String? lang, GameMode mode) =>
      'styles|${lang ?? ''}|${mode.name}';

  /// How many have each playstyle, by its ID; with no [lang], each in the one
  /// they played the most.
  Groups<Map<String, int>>? styleShare(String? lang, GameMode mode) => _read(
    _shareKey(lang, mode),
    (j) => Groups.read(j, (g) => g is Map ? g.cast<String, int>() : null),
  );

  Future<void> loadStyleShare(String? lang, GameMode mode) => _load(
    _shareKey(lang, mode),
    'styles',
    {'lang': ?lang, 'mode': mode.name},
    Fresh.slow,
  );

  static String _playerKey(String id, String lang) => 'player|$id|$lang';

  /// The playstyles of a friend or of a player who shows their name, the most
  /// played mode first.
  List<StyleNumbers>? stylesOf(String id, String lang) => _read(
    _playerKey(id, lang),
    (j) => [for (final s in j['styles'] as List) ?StyleNumbers.read(s)],
  );

  Future<void> loadStylesOf(String id, String lang) => _load(
    _playerKey(id, lang),
    'styles',
    {'id': id, 'lang': lang},
    Fresh.slow,
  );

  // ---- achievements

  /// With no [lang], those of every language.
  MedalShare? medals(String? lang) => _read(
    'medals|${lang ?? ''}',
    (j) => MedalShare(j['players'] as int?, {
      for (final MapEntry(:key, value: List v) in (j['have'] as Map).entries)
        '$key': (v[0] as int, v.length > 1 ? v[1] as int : null),
    }),
  );

  Future<void> loadMedals(String? lang) =>
      _load('medals|${lang ?? ''}', 'medals', {'lang': ?lang}, Fresh.slow);

  // ---- what is sent for them

  Future<void>? _sharing;

  /// Sends the playstyles and achievements that changed since they were last
  /// sent: after a sync, so with what other devices played.
  Future<void> share() =>
      _sharing ??= _share().whenComplete(() => _sharing = null);

  Future<void> _share() async {
    final account = _account;
    if (account == null) return;
    if (_sentFor != account) {
      _sentFor = account;
      _sent.clear();
      _sentAt.clear();
    }
    try {
      for (final (key, path, body) in _mine()) {
        final text = jsonEncode(body);
        if (_sent[key] == text) continue;
        // (every game changes the numbers of a playstyle a little: they go
        // when the playstyle itself is another one, or once in a while)
        final now = ServerCache.now().millisecondsSinceEpoch;
        if (path == 'styles' && _sent[key] != null) {
          final style = (jsonDecode(_sent[key]!) as Map)['style'];
          final at = _sentAt[key] ?? 0;
          if (style == body['style'] &&
              now >= at &&
              now - at < Fresh.slow.inMilliseconds) {
            continue;
          }
        }
        try {
          await sync.ask('PUT', path, body: body);
        } on ServerRefused catch (e) {
          appLog.w('stats', '$path refused: ${e.status} ${e.code}');
          // (one that is refused would be again)
          if (e.status != 400) return;
        }
        if (account != _account) return;
        _sent[key] = text;
        if (path == 'styles') _sentAt[key] = now;
        await _prefs?.setString(
          _key,
          jsonEncode({'account': account, 'sent': _sent, 'at': _sentAt}),
        );
      }
    } catch (e) {
      appLog.w('stats', 'could not be sent: ${e.runtimeType}');
    }
  }

  /// The player's playstyle in each language and mode they play, and their
  /// achievements in each language.
  Iterable<(String, String, Map<String, Object?>)> _mine() sync* {
    final h = state.history;
    final played = <(String, GameMode)>{
      for (final g in h.games)
        if (hasPlaystyle(g.mode)) (g.lang, g.mode),
    };
    for (final (lang, mode) in played) {
      final habits = habitsOf(h, mode: mode, lang: lang);
      final traits = traitsOf(h, mode: mode, lang: lang);
      int? whole(double? v, int low) => v?.round().clamp(low, 100);
      yield (
        'style|$lang|${mode.name}',
        'styles',
        {
          'lang': lang,
          'mode': mode.name,
          'style': state.styleIdOf(lang, mode),
          'games': habits.games,
          'skill': whole(traits?.skill, 0),
          'luck': whole(traits?.luck, -100),
          'risk': whole(traits?.risk, 0),
          'habits': {
            for (final b in Behaviour.values)
              b.label: (habits.share(b) * 100).round(),
          },
        },
      );
    }
    for (final lang in {for (final g in h.games) g.lang}) {
      yield (
        'medals|$lang',
        'medals',
        {
          'lang': lang,
          'ids': [
            for (final a in allAchievements)
              for (var i = 0; i < a.count; i++)
                if (i < (state.achOf(lang)[a.id]?.times ?? 0))
                  MedalShare.level(a.id, i),
          ],
        },
      );
    }
  }

  @override
  void dispose() {
    sync.removeListener(_synced);
    super.dispose();
  }
}
