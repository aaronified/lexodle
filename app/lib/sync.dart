import 'dart:async';
import 'dart:convert';
import 'dart:math' show Random;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'app_log.dart';
import 'backup.dart';
import 'clock.dart' show TrustedClock;
import 'collection.dart';
import 'daily.dart';
import 'history.dart';
import 'merge.dart';
import 'modes.dart';
import 'net_retry.dart';
import 'server_cache.dart';
import 'share_link.dart' show LinkGames;
import 'store.dart';
import 'update_check.dart' show appVersion, isNewer;
import 'words.dart' show WordBank;

/// Where sync stands, for the line in the profile card.
enum SyncStatus {
  signedOut,
  syncing,
  synced,

  /// Something waits to be sent: there is no connection, or no answer.
  waiting,

  /// The server no longer knows this device (not used for long, or signed out
  /// from elsewhere). The games stay here until the player signs in again.
  signInAgain,

  /// This version is too old for the server.
  mustUpdate,
}

/// What came of signing in.
enum SignInResult {
  done,

  /// The device holds games that are not known to be of this account: the
  /// player says whether they are theirs ([Sync.addGames] or
  /// [Sync.cancelSignIn]).
  askGames,
  failed,
}

/// The server turned a request away.
class ServerRefused implements Exception {
  const ServerRefused(this.status, this.code);
  final int status;
  final String code;
}

/// The account holds something only a newer version can read.
class _TooOld implements Exception {
  const _TooOld();
}

typedef _Account = ({String token, String who, String email, bool created});
typedef _Game = (GameRow, List<GuessRow>);

/// Keeps the games and the progress of a signed-in player the same on every
/// device, through Lexodle's server (`server/` in the repository).
///
/// Every finished game goes up at once, each once, under the ID of [gameKey].
/// Everything else ([progressToText]) is one text with a revision: a device
/// may only replace the revision it has seen, and when another was first it
/// fetches, joins the two ([mergeBackups]) and tries again, so nothing is
/// wiped. What others sent is fetched when the app opens, and joined only
/// while no page is open over the tabs, as joining numbers the history anew.
///
/// Playing never waits for any of this. The log says what was done, never a
/// word, a token or who signed in.
class Sync extends ChangeNotifier {
  Sync(this.state, {this.wait = const Duration(seconds: 3)});

  final AppState state;

  /// Told the end time of each game a player who signed in finishes, and again
  /// when more is known of it (see players.dart).
  void Function(int at)? onGame;

  /// Called when all is synced after dailies were sent, with their languages:
  /// the server counts them from then on.
  void Function(Set<String> langs)? onDailiesSent;

  /// The languages of the dailies sent that [onDailiesSent] was not told yet.
  final _dailiesSent = <String>{};

  /// Told how many games came from the account, each time some were put in.
  void Function(int games)? onJoined;

  /// How long after a change it is sent, so that what a finished game changes
  /// goes together.
  final Duration wait;

  /// Makes the client the requests use; tests put a fake one here.
  static http.Client Function() clientFactory = http.Client.new;

  /// Whether what others played may be put in now (see main.dart).
  bool Function() mayJoin = () => true;

  static const _key = 'sync';
  static const _timeout = Duration(seconds: 20);
  static const _retryAfter = Duration(minutes: 1);

  /// The limits of one upload (see LIMITS in the server).
  static const _gamesAtOnce = 100;
  static const _charsAtOnce = 400000;
  static const _charsOfGame = 100000;
  static const _charsOfId = 120;

  Uri _server = Uri.parse('https://lexodle.aaronified.workers.dev');
  SharedPreferences? _prefs;
  late final http.Client _client = clientFactory();

  // ---- what is kept

  String? _token;

  /// Google's number of the account the games here were joined with. It stays
  /// after signing out, so that signing in again asks nothing.
  String? _who;

  /// Shown so the player knows the account; it never leaves the device.
  String _email = '';

  /// The end times of the games the account does not have yet; null before the
  /// first joining, when it is not known.
  Set<int>? _pending;

  /// Whether something beside the games changed here since it was last sent.
  var _dirty = false;

  /// The last game fetched, by the server's count.
  var _after = 0;

  /// The revision of the progress last seen, and the lex it held.
  var _rev = 0;
  int? _lexBase;

  /// The progress sent last, by its name, and the lex in it: when the answer
  /// was lost, this tells our own text from another device's.
  (String, int)? _tried;

  /// The day the player was last told to update.
  String _said = '';

  /// When what other devices played was last fetched, in milliseconds.
  var _fetched = 0;

  // ---- what is not

  _Account? _picked;
  Future<void>? _run;
  Timer? _timer;
  var _full = false, _again = false, _held = false;
  var _joining = false, _tooOld = false;
  var _new = false;
  var _fetching = 0;
  var _changes = 0;
  final _touched = <int>{};
  DateTime? _last;

  SyncStatus get status {
    if (_token == null) {
      return _email.isEmpty ? SyncStatus.signedOut : SyncStatus.signInAgain;
    }
    if (_tooOld) return SyncStatus.mustUpdate;
    if (_run != null) return SyncStatus.syncing;
    return (_pending?.isEmpty ?? false) && !_dirty
        ? SyncStatus.synced
        : SyncStatus.waiting;
  }

  String get email => _email;

  /// The account signed in here, or null: what is kept of the other players is
  /// this one's.
  String? get account => _token == null ? null : _who;

  /// Whether the account was made by signing in here just now, so that nothing
  /// is to come from it.
  bool get isNew => _new;

  /// How many games of the account have arrived of those being fetched.
  int get fetching => _fetching;

  /// Whether the games here are still joined with an account: not after it was
  /// deleted, or the games went from this device.
  bool get joined => _who != null;

  /// When everything was last the same here and there.
  DateTime? get last => _last;

  /// How many games wait to be sent.
  int get waitingGames => _pending?.length ?? state.history.games.length;

  /// Reads what is kept, listens for play, and syncs when signed in. Called
  /// once, after [AppState.load].
  Future<void> start() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      final raw = _prefs?.getString(_key);
      if (raw != null) _read(jsonDecode(raw) as Map<String, dynamic>);
    } catch (e) {
      appLog.w('sync', 'what was kept could not be read: ${e.runtimeType}');
    }
    state.onProgress = _changed;
    notifyListeners();
    if (_token == null) return;
    await _findServer();
    await resumed();
  }

  /// The app was started or came back: sends what waits, and fetches what
  /// other devices played unless that was done a moment ago ([Fresh.sync]).
  /// Coming back happens all the time (a dialog of the system is enough), so
  /// it must not cost a request each time.
  Future<void> resumed() {
    final since = ServerCache.now().millisecondsSinceEpoch - _fetched;
    return sync(full: since < 0 || since >= Fresh.sync.inMilliseconds);
  }

  void _read(Map<String, dynamic> j) {
    _who = j['who'] as String?;
    _token = j['token'] as String?;
    _email = j['email'] as String? ?? '';
    _pending = (j['pending'] as List?)?.cast<int>().toSet();
    _dirty = j['dirty'] == true;
    _after = j['after'] as int? ?? 0;
    _rev = j['rev'] as int? ?? 0;
    _lexBase = j['lex'] as int?;
    _said = j['said'] as String? ?? '';
    _fetched = j['fetched'] as int? ?? 0;
    // (the last one read, for a start with no connection)
    if (j['fresh'] case final Map block) Fresh.read(block);
    _tried = switch (j['tried']) {
      [final String save, final int lex] => (save, lex),
      _ => null,
    };
  }

  void _save() {
    try {
      final tried = _tried;
      _prefs
          ?.setString(
            _key,
            jsonEncode({
              'who': ?_who,
              'token': ?_token,
              if (_email.isNotEmpty) 'email': _email,
              'pending': ?_pending?.toList(),
              'dirty': _dirty,
              'after': _after,
              'rev': _rev,
              'lex': ?_lexBase,
              if (_said.isNotEmpty) 'said': _said,
              if (_fetched > 0) 'fetched': _fetched,
              'fresh': Fresh.block,
              if (tried != null) 'tried': [tried.$1, tried.$2],
            }),
          )
          .then((ok) {
            if (!ok) appLog.e('sync', 'where sync stands was not saved');
          })
          .catchError((Object e) {
            appLog.e('sync', 'where sync stands failed: ${e.runtimeType}');
          });
    } catch (e) {
      appLog.e('sync', 'where sync stands failed: ${e.runtimeType}');
    }
  }

  /// A page on the site says where the server is and the oldest version it
  /// takes, so a server that moves can still tell the apps already installed.
  Future<void> _findServer() async {
    try {
      final page = kIsWeb
          ? Uri.base.resolve('server.json')
          : Uri.parse('${TrustedClock.hostUrl}server.json');
      final r = await _client.get(page).timeout(const Duration(seconds: 5));
      if (r.statusCode != 200) return;
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
      final at = Uri.tryParse('${j['server']}');
      if (at != null && at.isScheme('https') && at.host.isNotEmpty) {
        _server = at;
      }
      _tooOld = isNewer('${j['oldest']}', appVersion);
      // (how long answers are kept: the site can change it for every app)
      Fresh.read(j['fresh']);
      _save();
    } catch (e) {
      appLog.i('sync', 'the server page did not answer: ${e.runtimeType}');
    }
  }

  // ---- the account

  /// Signs in with [idToken], what Google gave for the account picked.
  Future<SignInResult> signIn(String idToken) async {
    try {
      final (who, email) = _accountOf(idToken);
      final a = await _send(
        'POST',
        'signin',
        body: jsonEncode({'idToken': idToken}),
      );
      final picked = _picked = (
        token: a['token'] as String,
        who: who,
        email: email,
        created: a['created'] == true,
      );
      appLog.i('sync', 'signed in');
      if (who != _who && state.history.games.isNotEmpty) {
        return SignInResult.askGames;
      }
      _begin(picked);
      return SignInResult.done;
    } on ServerRefused catch (e) {
      appLog.w('sync', 'sign-in refused: ${e.status} ${e.code}');
      if (e.status == 426) _tooOld = true;
    } catch (e) {
      appLog.w('sync', 'sign-in failed: ${e.runtimeType}');
    }
    return SignInResult.failed;
  }

  /// Whether the account picked was made just now. Until the player said whose
  /// the games here are, it is asked with [askPicked].
  bool get pickedNew => _picked?.created ?? false;

  Future<Map> askPicked(String method, String path) =>
      _send(method, path, token: _picked?.token);

  /// The games here are the player's: they are joined with the account's.
  void addGames() {
    if (_picked case final a?) _begin(a);
  }

  /// The games here are someone else's: nothing changes, and an account made
  /// just now goes again.
  Future<void> cancelSignIn() async {
    final a = _picked;
    _picked = null;
    if (a == null) return;
    await _tell(
      a.created ? 'DELETE' : 'POST',
      a.created ? 'account' : 'signout',
      a.token,
    );
  }

  void _begin(_Account a) {
    // (one just made is empty, whatever this device sent to one before it)
    if (a.created || a.who != _who) _forgetJoined();
    _picked = null;
    _new = a.created;
    _who = a.who;
    _token = a.token;
    _email = a.email;
    _save();
    notifyListeners();
    unawaited(sync());
  }

  /// Signs out. With [clear] the games go from this device too, once they have
  /// all reached the account; false when they have not, and nothing changes.
  Future<bool> signOut({bool clear = false}) async {
    if (clear) {
      await sync(full: false);
      if (status != SyncStatus.synced) return false;
    }
    final token = _token;
    _timer?.cancel();
    _token = null;
    _email = '';
    _dailiesSent.clear();
    if (clear) {
      _who = null;
      _forgetJoined();
      state.forgetProgress();
    }
    _save();
    notifyListeners();
    if (token != null) await _tell('POST', 'signout', token);
    return true;
  }

  /// Erases the account on the server, for every device; what is here stays.
  /// False when the server did not answer, and nothing changes.
  Future<bool> deleteAccount() async {
    final token = _token;
    if (token == null) return false;
    _timer?.cancel();
    await _run;
    if (!await _tell('DELETE', 'account', token)) return false;
    _token = null;
    _who = null;
    _email = '';
    _dailiesSent.clear();
    _forgetJoined();
    _save();
    notifyListeners();
    return true;
  }

  /// A backup file took the place of what was here: it is joined with the
  /// account as on a device that just signed in.
  void backupRestored() {
    if (_who == null) return;
    _forgetJoined();
    _save();
    notifyListeners();
    unawaited(sync());
  }

  void _forgetJoined() {
    _pending = null;
    _dirty = true;
    _after = 0;
    _rev = 0;
    _lexBase = null;
    _tried = null;
    _last = null;
  }

  Future<bool> _tell(String method, String path, String token) async {
    try {
      await _send(method, path, token: token);
      return true;
    } on ServerRefused catch (e) {
      // (a session that is gone is as good as signed out, but erases nothing)
      if (e.status == 401 && method == 'POST') return true;
      appLog.w('sync', '$path refused: ${e.status} ${e.code}');
    } catch (e) {
      appLog.w('sync', '$path failed: ${e.runtimeType}');
    }
    return false;
  }

  /// The number Google has for the account and its address, read from the middle
  /// part of its token. Whether the token is good is for the server to say.
  static (String, String) _accountOf(String idToken) {
    final part = base64Url.normalize(idToken.split('.')[1]);
    final j = jsonDecode(utf8.decode(base64Url.decode(part))) as Map;
    // (one with no address is still told from signed out)
    return (j['sub'] as String, j['email'] as String? ?? 'google');
  }

  // ---- when

  /// Something was played: noted at once, sent a moment later.
  void _changed(int? at) {
    if (_joining || _who == null) return;
    _changes++;
    _dirty = true;
    if (at != null) {
      _pending?.add(at);
      _touched.add(at);
    }
    _save();
    if (_token == null) return;
    if (at != null) onGame?.call(at);
    _timer?.cancel();
    _timer = Timer(wait, () => sync(full: false));
    notifyListeners();
  }

  /// Whether to say now that the app must be updated: once a day.
  bool sayMustUpdate() {
    final today = dailyDate();
    if (status != SyncStatus.mustUpdate || _said == today) return false;
    _said = today;
    _save();
    return true;
  }

  /// The pages over the tabs were closed: what waited for that is joined now.
  void pagesClosed() {
    if (_held) unawaited(sync());
  }

  /// Sends what waits and, when [full], fetches what others played. Never
  /// throws; [status] says what came of it.
  Future<void> sync({bool full = true}) {
    if (_token == null || _tooOld) return Future.value();
    if (full) _full = true;
    _timer?.cancel();
    if (_run case final run?) {
      _again = true;
      return run;
    }
    final run = _run = _loop();
    notifyListeners();
    return run;
  }

  Future<void> _loop() async {
    // (so that [_run] is set before anything can end)
    await null;
    try {
      do {
        _again = false;
        _held = false;
        await _once();
      } while (_again && _token != null);
      if (!_held) _last = DateTime.now();
    } on _TooOld {
      _tooOld = true;
      appLog.w('sync', 'the account is from a newer version');
    } on ServerRefused catch (e) {
      appLog.w('sync', 'refused: ${e.status} ${e.code}');
      if (e.status == 426) _tooOld = true;
      if (e.status == 401) {
        _token = null;
        _save();
      }
      if (e.status >= 500) _later();
    } catch (e) {
      appLog.w('sync', 'stopped: ${e.runtimeType}');
      if (e is http.ClientException || e is TimeoutException) _later();
    } finally {
      _run = null;
      _tellDailies();
      notifyListeners();
    }
  }

  void _tellDailies() {
    if (_dailiesSent.isEmpty || status != SyncStatus.synced) return;
    final langs = _dailiesSent.toSet();
    _dailiesSent.clear();
    try {
      onDailiesSent?.call(langs);
    } catch (e) {
      appLog.w('sync', 'the dailies sent could not be told: ${e.runtimeType}');
    }
  }

  void _later() {
    if (_token == null) return;
    _timer?.cancel();
    _timer = Timer(_retryAfter, () => sync(full: false));
  }

  Future<void> _once() async {
    for (var i = 0; i < 4; i++) {
      // (the games before the progress: whoever reads the progress then finds
      // every game it counts)
      if (_pending != null) await _sendGames();
      if (_full || _pending == null) {
        if (!await _fetch()) return;
        _full = false;
        _fetched = ServerCache.now().millisecondsSinceEpoch;
        _save();
        await _sendGames();
      }
      if (!_dirty || await _sendProgress()) return;
      _full = true; // another device was first
    }
    throw const ServerRefused(409, 'changed');
  }

  // ---- sending

  Future<void> _sendGames() async {
    while (_pending?.isNotEmpty ?? false) {
      final waiting = _pending!;
      final sent = <int>{}, ids = <String>{}, dailies = <String>{};
      final games = <String>[];
      var size = 0;
      for (final g in state.history.games) {
        if (!waiting.contains(g.at)) continue;
        final id = gameKey(g), body = jsonEncode(_bodyOf(g));
        // (one the server would not take must not hold up the others)
        if (body.length > _charsOfGame ||
            id.length > _charsOfId ||
            g.at < 1000000000000 ||
            !ids.add(id)) {
          appLog.w('sync', 'a game cannot be sent: ${g.mode.name}');
          sent.add(g.at);
          continue;
        }
        if (games.length == _gamesAtOnce ||
            (games.isNotEmpty && size + body.length > _charsAtOnce)) {
          break;
        }
        games.add('{"id":${jsonEncode(id)},"body":$body}');
        size += body.length;
        sent.add(g.at);
        if (g.countsAsDaily) dailies.add(g.lang);
      }
      _touched.clear();
      if (games.isNotEmpty) {
        await _send('POST', 'games', body: '{"games":[${games.join(',')}]}');
        _dailiesSent.addAll(dailies);
      }
      final left = _pending;
      if (left == null) return;
      if (sent.isEmpty) {
        left.clear(); // these are in the history no more
      } else {
        // (one that changed on the way goes again)
        left.removeAll(sent.difference(_touched));
      }
      _save();
      notifyListeners();
    }
  }

  /// A game as the server keeps it: the row by the names of its fields, its
  /// mode by name (an index is known only to a version that has the mode), and
  /// its guesses.
  Map<String, Object> _bodyOf(GameRow g) => {
    ...g.toJson()..remove('id'),
    'mode': g.mode.name,
    'guesses': [
      for (final r in state.history.guessesOf(g.id)) r.withGame(0).toRow(),
    ],
  };

  /// Whether the progress was taken; false when another device was first.
  Future<bool> _sendProgress() async {
    final changes = _changes, lex = state.lex.balance;
    final random = Random();
    final save = [
      for (var i = 0; i < 4; i++) random.nextInt(1 << 30).toRadixString(36),
    ].join('-');
    _tried = (save, lex);
    _save();
    try {
      final a = await _send(
        'PUT',
        'progress',
        query: {'rev': '$_rev'},
        body: progressToText(state, save: save),
      );
      _rev = a['rev'] as int;
    } on ServerRefused catch (e) {
      if (e.status == 409) return false;
      rethrow;
    }
    _lexBase = lex;
    _tried = null;
    if (_changes == changes) _dirty = false;
    _save();
    return true;
  }

  // ---- fetching

  /// Fetches what the account has and this device does not, and joins the two.
  /// False when it has to wait until the pages over the tabs are closed.
  Future<bool> _fetch() async {
    await WordBank.languages(); // (the achievements count them)
    // (the progress first, see [_once])
    final p = await _send('GET', 'progress');
    final rev = p['rev'] as int, progress = p['progress'] as Map?;
    final fetched = <_Game>[];
    var after = _after, more = true;
    _fetching = 0;
    while (more) {
      final page = await _send('GET', 'games', query: {'after': '$after'});
      for (final g in page['games'] as List) {
        if (_gameOf(g as Map) case final read?) fetched.add(read);
      }
      if (fetched.length != _fetching) {
        _fetching = fetched.length;
        notifyListeners();
      }
      after = page['next'] as int;
      more = page['more'] == true;
    }

    // what we sent last did arrive, though the answer to it was lost
    if (_tried case (final save, final lex)?) {
      if (progress?['save'] == save) {
        _rev = rev;
        _lexBase = lex;
      }
      _tried = null;
    }
    // (from here on nothing waits, so nothing is played in between)
    final here = {for (final g in state.history.games) gameKey(g)};
    final fresh = [
      for (final g in fetched)
        if (!here.contains(gameKey(g.$1))) g,
    ];
    final first = _pending == null;
    if (first && progress == null && fetched.isEmpty) {
      // a new account
      _pending = {for (final g in state.history.games) g.at};
      _dirty = true;
    } else if (first || fresh.isNotEmpty || rev != _rev) {
      if (!mayJoin()) {
        _held = true;
        _full = true;
        return false;
      }
      final there = {for (final g in fetched) gameKey(g.$1)};
      final unsent = {
        for (final g in state.history.games)
          if (!there.contains(gameKey(g))) g.at,
      };
      _join(progress, first ? fetched : fresh, fresh);
      if (first) {
        _pending = unsent;
        _dirty = true;
      }
    }
    _after = after;
    _rev = rev;
    _save();
    return true;
  }

  /// A game as [_bodyOf] wrote it, or null for one that cannot be read, which
  /// is left out.
  _Game? _gameOf(Map g) {
    try {
      final j = (g['body'] as Map).cast<String, dynamic>();
      final mode = GameMode.values.where((m) => m.name == j['mode']);
      if (mode.isEmpty) throw const _TooOld();
      return (
        GameRow.fromJson({...j, 'id': 0, 'mode': mode.single.index}),
        [for (final r in j['guesses'] as List) GuessRow.fromAny(r)],
      );
    } on _TooOld {
      rethrow;
    } catch (e) {
      appLog.w('sync', 'a game could not be read: ${e.runtimeType}');
      return null;
    }
  }

  /// Joins what is here with the account's [progress] and [games] (all of them
  /// the first time, then those that are new). [fresh] are the games this
  /// device did not have.
  void _join(Map? progress, List<_Game> games, List<_Game> fresh) {
    final pending = _pending;
    final stage = state.firstRunStage;
    final theirs = [
      // (what this device has sent, or fetched before, the account has)
      if (pending != null)
        for (final g in state.history.games)
          if (!pending.contains(g.at)) (g, state.history.guessesOf(g.id)),
      ...games,
    ]..sort((a, b) => a.$1.at.compareTo(b.$1.at));
    final Backup kept;
    try {
      kept = progress == null
          ? Backup(
              exported: DateTime.now(),
              settings: const {},
              stats: Stats(),
              achievements: const {},
              collected: Collection(),
            )
          : parseBackup(jsonEncode(progress));
    } on BackupRefused catch (e) {
      if (e.problem == BackupProblem.newer) throw const _TooOld();
      rethrow;
    }
    final mine = parseBackup(progressToText(state, save: ''));
    final joined = mergeBackups(
      _with(mine, state.history, linkGames: state.linkGames),
      _with(
        kept,
        History(
          games: [
            for (final (i, (g, _)) in theirs.indexed)
              GameRow.fromJson({...g.toJson(), 'id': i}),
          ],
          guesses: [
            for (final (i, (_, rows)) in theirs.indexed)
              for (final r in rows) r.withGame(i),
          ],
        ),
      ),
      lexBase: _lexBase,
    );
    _joining = true;
    try {
      state.restore(
        settings: state.settingsJson(),
        stats: joined.stats,
        ach: joined.achievements,
        languages: joined.languages,
        history: joined.history,
        learn: joined.learn,
        collected: joined.collected,
        lex: joined.lex,
        linkGames: joined.linkGames,
        tiles: joined.tiles,
      );
      // (an account nothing was played with is no reason to skip the first run)
      if (state.history.games.isEmpty) state.setFirstRunStage(stage);
      if (fresh.isNotEmpty) {
        // what the games add up to together can be more than on either side
        final (global, byLang) = state.achievementsKept;
        state.rebuildAchievements();
        final (newGlobal, newByLang) = state.achievementsKept;
        state.setAchievements(keepHigher(global, newGlobal), {
          for (final l in {...byLang.keys, ...newByLang.keys})
            l: keepHigher(byLang[l] ?? const {}, newByLang[l] ?? const {}),
        });
        _fillDailies(fresh);
      }
    } finally {
      _joining = false;
    }
    _lexBase = kept.lex?.balance;
    appLog.i('sync', 'joined: ${fresh.length} games of another device');
    if (fresh.isNotEmpty) onJoined?.call(fresh.length);
  }

  static Backup _with(Backup b, History history, {LinkGames? linkGames}) =>
      Backup(
        exported: b.exported,
        settings: b.settings,
        tiles: b.tiles,
        stats: b.stats,
        achievements: b.achievements,
        languages: b.languages,
        history: history,
        learn: b.learn,
        collected: b.collected,
        lex: b.lex,
        linkGames: linkGames ?? b.linkGames,
      );

  /// The dailies of the last week that were finished elsewhere open here as
  /// they ended, and cannot be played again.
  void _fillDailies(List<_Game> fresh) {
    final oldest = dailyShift(dailyDate(), -7);
    for (final (g, rows) in fresh) {
      if (!g.countsAsDaily || g.daily.compareTo(oldest) < 0) continue;
      if (state.dailyFor(g.lang, g.daily, g.mode)?.over ?? false) continue;
      state.clearProgress('d|${g.lang}|${g.daily}|${g.mode.name}');
      state.saveDaily(
        g.lang,
        g.daily,
        [for (final r in rows) r.word],
        won: g.won,
        mode: g.mode,
      );
    }
  }

  // ---- the requests

  /// Asks the server something for the player signed in (see players.dart):
  /// throws [ServerRefused], or what the connection failed with.
  Future<Map> ask(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
  }) async {
    if (_tooOld) throw const ServerRefused(426, 'update_needed');
    try {
      return await _send(
        method,
        path,
        query: query,
        body: body == null ? null : jsonEncode(body),
      );
    } on ServerRefused catch (e) {
      if (e.status == 401 && _token != null) {
        _token = null;
        _save();
        notifyListeners();
      }
      if (e.status == 426) {
        _tooOld = true;
        notifyListeners();
      }
      rethrow;
    }
  }

  /// Where the live versus [id] is played, and what to say to be let in: a
  /// browser sends no headers with a WebSocket, so the token goes as its second
  /// protocol. Null when signed out.
  (Uri, List<String>)? liveAddress(String id) => _token == null
      ? null
      : (
          _server.replace(
            scheme: _server.isScheme('http') ? 'ws' : 'wss',
            path: '/v1/versus/live',
            queryParameters: {'id': id, 'version': appVersion},
          ),
          ['lexodle', _token!],
        );

  Future<Map> _send(
    String method,
    String path, {
    String? token,
    Map<String, String>? query,
    String? body,
  }) async {
    final bearer = token ?? _token;
    if (bearer == null && path != 'signin') {
      throw const ServerRefused(401, 'signed_out');
    }
    final uri = _server.replace(path: '/v1/$path', queryParameters: query);
    final r = await retryDropped(() async {
      final q = http.Request(method, uri)
        ..headers['lexodle-version'] = appVersion;
      if (path != 'signin') q.headers['authorization'] = 'Bearer $bearer';
      if (body != null) {
        q.headers['content-type'] = 'application/json';
        q.bodyBytes = utf8.encode(body);
      }
      final sent = await _client.send(q).timeout(_timeout);
      return http.Response.fromStream(sent).timeout(_timeout);
    }, tag: 'sync');
    final Object? answer;
    try {
      answer = jsonDecode(utf8.decode(r.bodyBytes));
    } on FormatException {
      throw ServerRefused(r.statusCode == 200 ? 502 : r.statusCode, 'not_json');
    }
    if (r.statusCode != 200 || answer is! Map) {
      throw ServerRefused(
        r.statusCode,
        answer is Map ? '${answer['error']}' : 'not_json',
      );
    }
    return answer;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _client.close();
    if (state.onProgress == _changed) state.onProgress = null;
    super.dispose();
  }
}
