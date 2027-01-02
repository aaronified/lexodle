import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'app_log.dart';
import 'sync.dart' show ServerRefused;

/// How long what the server answered is taken as it is before it is asked for
/// again. The defaults are here; the page on the site that says where the
/// server is (`server.json`) may carry a `fresh` block of minutes by these
/// names, so they can be changed for every app without a new version.
class Fresh {
  static const _defaults = <String, int>{
    // today's leaderboard and what it adds up to
    'board': 10,
    // those of 7 and 30 days
    'boardDays': 60,
    // the today tab's counts
    'today': 15,
    // the friends and the versus games, looked at when the app comes back
    'friends': 15,
    'versus': 5,
    // what other devices played, fetched when the app comes back
    'sync': 2,
    // achievements, playstyles and trends of everyone; your playstyle sent
    'slow': 360,
  };
  static final _minutes = Map.of(_defaults);

  static Duration _of(String name) => Duration(minutes: _minutes[name]!);
  static Duration get board => _of('board');
  static Duration get boardDays => _of('boardDays');
  static Duration get today => _of('today');
  static Duration get friends => _of('friends');
  static Duration get versus => _of('versus');
  static Duration get sync => _of('sync');
  static Duration get slow => _of('slow');

  /// Takes the `fresh` block of `server.json`: each from a minute to a day, and
  /// the default for what it does not name. Never throws.
  static void read(Object? block) {
    _minutes
      ..clear()
      ..addAll(_defaults);
    if (block is! Map) return;
    for (final name in _defaults.keys) {
      if (block[name] case final num m when m.isFinite) {
        _minutes[name] = m.round().clamp(1, 24 * 60);
      }
    }
  }

  /// What is in use now, to keep for a start with no connection.
  static Map<String, int> get block => Map.of(_minutes);
}

/// How asking through the cache ended.
enum Served {
  /// What is kept is young enough: nothing was asked.
  fresh,

  /// The server answered, and the answer is kept.
  got,

  /// The server said no in a way that will not change soon (403, 404): nothing
  /// is kept, and it is not asked again before the answer would be old.
  refused,

  /// No answer: what was kept stays, and it is asked again a while later.
  failed,
}

/// What the server answered last, by a key that names the question, for one
/// account: so that a page opened again, a tab gone back to or the app started
/// again asks nothing while the answer is young enough. Kept in memory and on
/// the device. Nothing of it is ever logged but the kind of an error.
class ServerCache {
  static const _index = 'served';
  static const _most = 40;
  static const _mostBoards = 12;
  static const _waits = [
    Duration(seconds: 15),
    Duration(seconds: 30),
    Duration(minutes: 1),
    Duration(minutes: 2),
    Duration(minutes: 5),
  ];

  SharedPreferences? _prefs;
  String? _account;

  /// When each was answered, and the answer as it came.
  final _kept = <String, (DateTime, Map)>{};

  /// Not asked again before this: after no answer, or a refusal.
  final _wait = <String, DateTime>{};
  final _fails = <String, int>{};
  final _refused = <String>{};
  final _asking = <String, Future<(Served, Object?)>>{};

  /// The request each key waits for: [stale] takes it away, as what it brings
  /// is from before the change.
  final _request = <String, Object>{};

  /// Counts the accounts, so that an answer on its way to one is not kept for
  /// the next.
  var _turn = 0;

  /// The time, for tests to move.
  static DateTime Function() now = DateTime.now;

  static String _name(String key) => '$_index|$key';
  static String _kind(String key) => key.split('|').first;

  /// Reads what was kept, and whose it is; what is older than a day is dropped.
  /// Called before anyone is signed in: [account] then drops it all if it is
  /// of another one.
  Future<void> start() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      final raw = _prefs?.getString(_index);
      if (raw == null) return;
      final j = jsonDecode(raw) as Map;
      final keys = (j['keys'] as List).cast<String>();
      _account = j['account'] as String?;
      final oldest = now().subtract(const Duration(days: 1));
      for (final k in keys) {
        try {
          final e = jsonDecode(_prefs?.getString(_name(k)) ?? 'null');
          // (one that was to be asked for again)
          if (e == null) throw StateError('stale');
          final at = DateTime.fromMillisecondsSinceEpoch(e['at'] as int);
          // (a clock that went back does not make an answer fresh for ever)
          if (at.isBefore(oldest) || at.isAfter(now())) throw StateError('old');
          _kept.putIfAbsent(k, () => (at, e['answer'] as Map));
        } catch (e) {
          if (e is! StateError) {
            appLog.w('cache', 'an answer could not be read: ${e.runtimeType}');
          }
          await _prefs?.remove(_name(k));
        }
      }
      _saveIndex();
    } catch (e) {
      appLog.w('cache', 'what was kept could not be read: ${e.runtimeType}');
    }
  }

  /// Someone else signed in, or nobody: nothing of one account is shown to
  /// another.
  void account(String? account) {
    if (account == _account) return;
    _account = account;
    _turn++;
    final keys = _kept.keys.toList();
    _kept.clear();
    _wait.clear();
    _fails.clear();
    _refused.clear();
    _asking.clear();
    _request.clear();
    try {
      for (final k in keys) {
        unawaited(_prefs?.remove(_name(k)).catchError(_notSaved));
      }
      _saveIndex();
    } catch (e) {
      appLog.w('cache', 'could not be cleared: ${e.runtimeType}');
    }
  }

  bool _notSaved(Object e) {
    appLog.w('cache', 'could not be kept: ${e.runtimeType}');
    return false;
  }

  void _saveIndex() {
    try {
      unawaited(
        _prefs
            ?.setString(
              _index,
              jsonEncode({'account': _account, 'keys': _kept.keys.toList()}),
            )
            .catchError(_notSaved),
      );
    } catch (e) {
      _notSaved(e);
    }
  }

  /// The answer kept for [key], however old; null with none.
  Map? read(String key) => _kept[key]?.$2;

  /// Whether [key] was refused when it was last asked for, and is not due.
  bool refused(String key) => _refused.contains(key) && !_due(key, null);

  /// Whether [key] would be asked for now.
  bool due(String key, Duration window) => _due(key, window);

  bool _due(String key, Duration? window) {
    if (_wait[key] case final at? when now().isBefore(at)) return false;
    if (window == null) return true;
    final at = _kept[key]?.$1;
    return at == null || !now().isBefore(at.add(window));
  }

  /// Keeps [answer] as what the server said of [key] just now.
  void put(String key, Map answer) {
    _kept.remove(key);
    _kept[key] = (now(), answer);
    _wait.remove(key);
    _fails.remove(key);
    _refused.remove(key);
    // (the ones asked for the longest ago go first)
    final boards = _kept.keys.where((k) => _kind(k) == 'board').toList();
    final gone = [
      if (boards.length > _mostBoards) boards.first,
      if (_kept.length > _most) _kept.keys.first,
    ];
    try {
      for (final k in gone) {
        _kept.remove(k);
        unawaited(_prefs?.remove(_name(k)).catchError(_notSaved));
      }
      unawaited(
        _prefs
            ?.setString(
              _name(key),
              jsonEncode({
                'at': now().millisecondsSinceEpoch,
                'answer': answer,
              }),
            )
            .catchError(_notSaved),
      );
      _saveIndex();
    } catch (e) {
      _notSaved(e);
    }
  }

  /// Asks for [key] with [ask] unless its answer is younger than [window], once
  /// for all who ask meanwhile. Never throws: the second value is what it
  /// failed with or was refused by.
  Future<(Served, Object?)> load(
    String key,
    Duration window,
    Future<Map> Function() ask,
  ) {
    if (!_due(key, window)) {
      return Future.value((
        _refused.contains(key) ? Served.refused : Served.fresh,
        null,
      ));
    }
    return _asking[key] ??= () async {
      final turn = _turn;
      final request = _request[key] = Object();
      bool outdated() => !identical(_request[key], request);
      try {
        final answer = await ask();
        if (turn != _turn) return (Served.failed, null);
        // (asked anew, or what was since asked anew is waited for)
        if (outdated()) return await load(key, window, ask);
        put(key, answer);
        return (Served.got, null);
      } on ServerRefused catch (e) {
        appLog.w('cache', '${_kind(key)} refused: ${e.status} ${e.code}');
        if (turn != _turn) return (Served.failed, e);
        final no = e.status == 403 || e.status == 404;
        // (a server that is busy or down is not asked again at once)
        if (outdated()) {
          return no ? await load(key, window, ask) : (Served.failed, e);
        }
        if (no) {
          _refused.add(key);
          _wait[key] = now().add(window);
          return (Served.refused, e);
        }
        _failed(key);
        return (Served.failed, e);
      } catch (e) {
        appLog.w('cache', '${_kind(key)} failed: ${e.runtimeType}');
        if (turn == _turn && !outdated()) _failed(key);
        return (Served.failed, e);
      } finally {
        if (!outdated()) {
          _request.remove(key);
          unawaited(_asking.remove(key));
        }
      }
    }();
  }

  void _failed(String key) {
    final n = _fails[key] ?? 0;
    _fails[key] = n + 1;
    _wait[key] = now().add(_waits[n.clamp(0, _waits.length - 1)]);
  }

  /// What had no answer is asked for at the next look, not after its wait: the
  /// app came back, and the connection may have too. What the server refused
  /// keeps its wait.
  void retry() {
    _wait.removeWhere((k, _) => !_refused.contains(k));
    _fails.clear();
  }

  /// What starts with [prefix] is asked for at the next look, whatever its age;
  /// its answer stays to show meanwhile. An answer still on its way is not kept.
  void stale(String prefix) {
    for (final k in _kept.keys.where((k) => k.startsWith(prefix)).toList()) {
      _kept[k] = (DateTime.fromMillisecondsSinceEpoch(0), _kept[k]!.$2);
      try {
        unawaited(_prefs?.remove(_name(k)).catchError(_notSaved));
      } catch (e) {
        _notSaved(e);
      }
    }
    for (final m in [_wait, _fails]) {
      m.removeWhere((k, _) => k.startsWith(prefix));
    }
    _refused.removeWhere((k) => k.startsWith(prefix));
    _asking.removeWhere((k, _) => k.startsWith(prefix));
    _request.removeWhere((k, _) => k.startsWith(prefix));
  }
}
