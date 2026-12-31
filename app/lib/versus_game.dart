import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'app_log.dart';
import 'daily.dart';
import 'equations.dart';
import 'live_socket.dart';
import 'logic.dart' show chooseWord;
import 'modes.dart';
import 'players.dart';
import 'rescue.dart';
import 'share_link.dart' show givenOf, hideGuesses, revealGuesses;
import 'words.dart';

/// How long a live versus lasts, for both at once.
const liveTime = Duration(minutes: 5);

/// The modes a versus can be of: blitz and the mastermind draw their words as
/// they go, so two players would not have the same ones. A live one also needs
/// an end, which a mode with no limit on guesses has only once it is solved.
bool versusMode(GameMode mode, {required bool live}) =>
    mode != GameMode.blitz &&
    mode != GameMode.mastermind &&
    !(live && mode.unlimited);

/// The word length and the tries of a versus: the daily's.
({int length, int tries}) versusShape(GameMode mode) => (
  length: mode == GameMode.equations ? equationDailyLength : dailyLength,
  tries: mode == GameMode.lockdown ? lockdownTries : dailyTriesOf(mode),
);

/// The shape of [v], whose custom mode has one of its own; tries 0: no limit.
({int length, int tries}) versusShapeOf(Versus v) => switch (v.custom?.mode) {
  final m? => (length: m.length, tries: m.tries),
  _ => versusShape(v.mode),
};

/// The puzzle of a versus, as the server keeps it: the words are hidden as a
/// link hides guesses, so that the server's list shows none at a glance.
class VersusPuzzle {
  const VersusPuzzle(
    this.answers, {
    required this.length,
    required this.tries,
    this.given = const [],
  });
  final List<String> answers;

  /// The words a rescue opens with.
  final List<String> given;
  final int length, tries;

  String get text => Uri(
    queryParameters: {
      'n': '$length',
      't': '$tries',
      'w': hideGuesses(answers),
      if (given.isNotEmpty) 'o': hideGuesses(given),
    },
  ).query;

  /// Null for one this version cannot play.
  static VersusPuzzle? parse(String? text, GameMode mode) {
    try {
      if (text == null) return null;
      final q = Uri.splitQueryString(text);
      final length = int.parse(q['n']!);
      final answers = revealGuesses(q['w']!);
      if (answers == null ||
          answers.length != (mode.multi ? mode.boards : 1) ||
          answers.any((w) => w.length != length)) {
        return null;
      }
      return VersusPuzzle(
        answers,
        length: length,
        tries: int.parse(q['t']!),
        given: givenOf(q['o'], mode, length),
      );
    } catch (e) {
      appLog.w('versus', 'could not read a puzzle: ${e.runtimeType}');
      return null;
    }
  }

  /// A new one of [mode] from [bank], drawn as the dailies are; null when the
  /// language has too few words.
  static VersusPuzzle? draw(WordBank bank, GameMode mode, Random rng) {
    final (:length, :tries) = versusShape(mode);
    if (mode == GameMode.equations) bank = Equations.bankFor(bank);
    final pool = bank.answers(length);
    if (pool.length < mode.boards) return null;
    final weights = bank.drawWeights(length, versusDraw(mode));
    final answers = mode.multi
        ? chooseTargets(pool, weights, mode.boards, dailyShare, rng)
        : [chooseWord(pool, weights, rng)];
    return VersusPuzzle(
      answers,
      length: length,
      tries: tries,
      given: mode == GameMode.rescue
          ? pickRescue(
              answers,
              randomDraw(pool, weights, rng),
              plain: bank.language.code == 'en',
            )
          : const [],
    );
  }
}

/// How the words of a versus are drawn: as the dailies.
Draw versusDraw(GameMode mode) =>
    mode == GameMode.equations ? Draw.equal : Draw.sigmoid;

/// The other player's board of a live versus: the colours of each row, and its
/// guess once your own game is over.
class LiveBoard {
  /// Each a colourCode a tile, with a | between boards.
  List<String> rows = const [];

  /// The guess of each row, as far as the server tells them: only once it has
  /// your result, and '' for one that an older version of the app made.
  List<String> words = const [];

  /// How many tiles of the next row are filled.
  int typed = 0;
  bool done = false, here = false;
}

/// A versus being played on this device: what the others do, and how yours goes
/// to the server. A live one keeps a line to it open for as long as this is not
/// disposed, and opens it again whenever it is lost; its clock is the server's,
/// and runs whatever happens here.
class VersusGame extends ChangeNotifier {
  VersusGame(
    this._versus,
    this._players, {
    LiveConnect? connect,
    DateTime Function()? now,
  }) : _connect = connect ?? connector,
       _now = now ?? DateTime.now {
    _players.addListener(_heard);
    if (live && !_versus.over) unawaited(_open());
  }

  /// Opens the line of a live one; tests put a fake one here.
  static LiveConnect connector = connectLive;

  final Players _players;
  final LiveConnect _connect;
  final DateTime Function() _now;

  Versus _versus;
  Versus get versus => _versus;
  String get id => _versus.id;
  bool get live => _versus.live;

  /// The identity it is kept and counted under here (see linkGames).
  String get linkKey => 'v|$id';

  bool _disposed = false;

  void _tell() {
    if (!_disposed) notifyListeners();
  }

  void _heard() {
    final v = _players.versusOf(id);
    // (the list has no guesses: what one look at it gave is kept)
    if (v == null || identical(v, _versus)) return;
    if (!v.others.any((p) => p.game != null) &&
        _versus.others.any((p) => p.game != null)) {
      return;
    }
    _versus = v;
    _tell();
  }

  /// Asks how the others are doing.
  Future<void> refresh() async {
    final (_, v) = await _players.openVersus(id);
    if (v != null) _versus = v;
    _tell();
  }

  // ---- how it went

  bool _sent = false;
  Map<String, Object?>? _plain;
  Timer? _late;

  /// The game is over, with these guesses. The scores follow ([recorded]); when
  /// they take too long, or the page is left, it goes without them.
  void ended(List<String> guesses, {required bool won}) {
    if (_sent || _plain != null) return;
    _plain = {
      'score': won ? guesses.length : null,
      'skill': null,
      'luck': null,
      'risk': null,
      'game': {'g': guesses},
    };
    if (live) {
      final end = _ends;
      final left = end == null
          ? Duration.zero
          : end.difference(_serverNow) + const Duration(seconds: 2);
      _late = Timer(left.isNegative ? Duration.zero : left, () {
        unawaited(_send(_plain!));
      });
    }
  }

  void recorded(Map<String, Object?> result) => unawaited(_send(result));

  Future<void> _send(Map<String, Object?> result) async {
    if (_sent) return;
    _sent = true;
    _late?.cancel();
    var asked = await _players.finishVersus(id, result);
    // (a live one is soon over, so it cannot wait for the next sync)
    while (asked == Asked.offline && live && !_disposed && !_past) {
      await Future<void>.delayed(const Duration(seconds: 2));
      asked = await _players.finishVersus(id, result);
    }
    if (asked == Asked.done) {
      _told = true;
      _say({'done': true});
      // (the answer told how the others did: see _heard)
      return;
    }
    await _look();
  }

  bool _told = false;

  /// Whether the server says nothing more of it: a while after the end.
  bool get _past {
    final end = _ends;
    return end != null &&
        _serverNow.isAfter(end.add(const Duration(seconds: 6)));
  }

  /// Asks for the others' games, once they can be told.
  Future<void> _look() async {
    if (_disposed || !_sent) return;
    await refresh();
  }

  // ---- a live one

  final them = LiveBoard();

  /// Whether the line is lost, and what is shown is what came last.
  bool offline = false;

  /// Whether it was opened on another device, which has the line now.
  bool elsewhere = false;

  /// The server's clock less this device's.
  Duration _ahead = Duration.zero;
  DateTime? _starts, _ends;
  DateTime get _serverNow => _now().add(_ahead);

  /// The seconds to the start, once both are here; null before that.
  int? get countdown => _starts == null
      ? null
      : max(0, (_starts!.difference(_serverNow).inMilliseconds / 1000).ceil());

  /// Whether it can be played now.
  bool get begun => !live || (_starts != null && countdown == 0);

  /// Whether the other one can do nothing more in it.
  bool get themOver => them.done || _versus.over || _past;

  /// The time since it started, which runs on whatever happens here.
  Duration played() =>
      _starts == null ? Duration.zero : _serverNow.difference(_starts!);

  LiveSocket? _socket;
  int _tries = 0;
  Timer? _again, _beat, _count;
  bool _answered = true;

  /// Your rows, their colours and guesses, and how many of them the server has.
  final _rows = <(String, String)>[];
  int _had = 0, _typed = 0;

  Future<void> _open() async {
    if (_disposed || _socket != null || elsewhere) return;
    if (_past) return _over();
    try {
      final at = _players.sync.liveAddress(id);
      if (at == null) return;
      final socket = await _connect(
        at.$1,
        at.$2,
      ).timeout(const Duration(seconds: 8));
      if (_disposed) return socket.close();
      _socket = socket;
      _answered = true;
      _beat = Timer.periodic(const Duration(seconds: 10), (_) => _ping(socket));
      socket.said.listen(
        _hear,
        onError: (Object e) => appLog.w('versus', 'line: ${e.runtimeType}'),
        onDone: () => _lost(socket),
        cancelOnError: false,
      );
    } catch (e) {
      appLog.w('versus', 'no line: ${e.runtimeType}');
      _wait();
    }
  }

  /// A line can be dead with nobody saying so: one that does not answer is.
  void _ping(LiveSocket socket) {
    if (!_answered) {
      socket.close();
      return _lost(socket);
    }
    _answered = false;
    _write('ping');
  }

  void _lost(LiveSocket socket) {
    if (_socket != socket) return;
    _socket = null;
    _beat?.cancel();
    if (_disposed || _versus.over) return;
    if (socket.closeCode == 4000) {
      elsewhere = true;
      return _tell();
    }
    _wait();
  }

  void _wait() {
    if (_disposed) return;
    offline = true;
    _tell();
    _again?.cancel();
    _again = Timer(
      Duration(seconds: min(1 << min(_tries++, 3), 5)),
      () => unawaited(_open()),
    );
  }

  void _write(String text) {
    try {
      _socket?.send(text);
    } catch (e) {
      appLog.w('versus', 'could not say it: ${e.runtimeType}');
    }
  }

  void _say(Map<String, Object?> value) => _write(jsonEncode(value));

  void _hear(String text) {
    _answered = true;
    if (text == 'pong') return;
    try {
      final j = jsonDecode(text) as Map;
      if (j['now'] case final int now) {
        _ahead = DateTime.fromMillisecondsSinceEpoch(now).difference(_now());
      }
      if (j['starts'] case final int at) {
        _starts = DateTime.fromMillisecondsSinceEpoch(at);
        _ends = DateTime.fromMillisecondsSinceEpoch(j['ends'] as int);
        _countDown();
      }
      if (j['you'] case final Map you) {
        // connected: what was done with no line goes now
        offline = false;
        _tries = 0;
        _had = (you['rows'] as List).length;
        _sendRows();
        if (_told && you['done'] != true) _say({'done': true});
      }
      if (j['them'] case final Map t) {
        final was = them.done;
        if (t['rows'] case final List rows) {
          them.rows = [for (final r in rows) '$r'];
        }
        if (t['words'] case final List words) {
          them.words = [for (final w in words) '$w'];
        }
        if (t['typed'] case final int n) them.typed = n;
        if (t['done'] case final bool done) them.done = done;
        if (t['here'] case final bool here) them.here = here;
        if (them.done && !was) unawaited(_look());
      }
      _tell();
      if (j['over'] == true) _over();
    } catch (e) {
      appLog.w('versus', 'could not read a message: ${e.runtimeType}');
    }
  }

  /// Tells of each second to the start, and of the start.
  void _countDown() {
    if (_count != null || countdown == 0) return;
    _count = Timer.periodic(const Duration(milliseconds: 100), (t) {
      if (countdown != 0) return _tell();
      t.cancel();
      _tell();
    });
  }

  void _over() {
    _socket?.close();
    _socket = null;
    _beat?.cancel();
    _again?.cancel();
    offline = false;
    unawaited(refresh());
  }

  void _sendRows() {
    if (_socket == null || offline) return;
    for (; _had < _rows.length; _had++) {
      final (colours, word) = _rows[_had];
      _say({'row': colours, 'word': word, 'n': _had});
    }
    if (_typed > 0) _say({'typed': _typed});
  }

  /// Row [n] is made: the guess [word], in these colours. Told again it changes
  /// nothing.
  void row(int n, String colours, String word) {
    if (!live || n != _rows.length) return;
    _rows.add((colours, word));
    _typed = 0;
    _sendRows();
  }

  /// This many tiles of the row being typed are filled.
  void typed(int n) {
    if (!live || n == _typed) return;
    _typed = n;
    if (_socket != null && !offline) _say({'typed': n});
  }

  @override
  void dispose() {
    // (left before the scores were ready: it counts all the same)
    if (_plain case final plain? when !_sent) unawaited(_send(plain));
    _disposed = true;
    _players.removeListener(_heard);
    for (final t in [_late, _again, _beat, _count]) {
      t?.cancel();
    }
    _socket?.close();
    super.dispose();
  }
}
