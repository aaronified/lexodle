import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/live_socket.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/players.dart';
import 'package:lexodle/store.dart';
import 'package:lexodle/sync.dart';
import 'package:lexodle/versus_game.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_sync_server.dart';

class FakeSocket implements LiveSocket {
  final _in = StreamController<String>();
  final sent = <Object?>[];
  bool closed = false;

  @override
  int? closeCode;
  @override
  Stream<String> get said => _in.stream;
  @override
  void send(String text) => sent.add(text == 'ping' ? text : jsonDecode(text));
  @override
  void close() => closed = true;

  void tell(Object? value) => _in.add(jsonEncode(value));
  void lose([int? code]) {
    closeCode = code;
    unawaited(_in.close());
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final server = FakeServer();
  late Players players;
  late Sync sync;
  final sockets = <FakeSocket>[];
  final results = <Map<String, dynamic>>[];
  var reach = true;

  Map<String, Object?> versus({bool done = false, bool over = false}) => {
    'id': 'v1',
    'lang': 'en',
    'mode': 'classic',
    'puzzle': 'x',
    'live': true,
    'starts': null,
    'ends': 4000000000000,
    'over': over,
    'players': [
      {
        'player': {'id': 'me', 'name': 'me', 'you': true},
        'done': done,
      },
      {
        'player': {'id': 'ada', 'name': 'ada'},
        'done': over,
        if (over) ...{
          'score': 3,
          'game': {
            'g': ['crane', 'moist', 'slate'],
          },
        },
      },
    ],
  };

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    Sync.clientFactory = server.client;
    final state = AppState();
    sync = Sync(state, wait: Duration.zero);
    players = Players(sync, state);
    sockets.clear();
    results.clear();
    reach = true;
    server
      ..offline = false
      ..others['GET /v1/versus'] = ((_) => versus(done: true, over: true))
      ..others['POST /v1/versus/result'] = (b) {
        results.add(b);
        return versus(done: true);
      };
    await players.start();
    await sync.start();
    await sync.signIn(idToken('me'));
    while (sync.status == SyncStatus.syncing) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
  });

  tearDown(() {
    players.dispose();
    sync.dispose();
  });

  /// A live versus on a clock of the test's; the server's is a minute ahead.
  void live(
    void Function(FakeAsync time, VersusGame game, int Function() now) run,
  ) {
    fakeAsync((time) {
      final game = VersusGame(
        Versus.read(versus())!,
        players,
        now: () => DateTime.fromMillisecondsSinceEpoch(
          1000000 + time.elapsed.inMilliseconds,
        ),
        connect: (address, protocols) async {
          expect('$address', contains('/v1/versus/live?id=v1'));
          expect(protocols, ['lexodle', 'session0']);
          if (!reach) throw StateError('no way through');
          sockets.add(FakeSocket());
          return sockets.last;
        },
      );
      time.flushMicrotasks();
      run(time, game, () => 1060000 + time.elapsed.inMilliseconds);
      game.dispose();
      time.flushMicrotasks();
      time.elapse(const Duration(seconds: 30));
    }, initialTime: DateTime(2027));
    server.sessions.clear();
  }

  Map<String, Object?> hello(
    int now, {
    int? starts,
    List<String> mine = const [],
    List<String> theirs = const [],
  }) => {
    'now': now,
    'starts': starts,
    'ends': starts == null ? null : starts + 300000,
    'you': {'rows': mine, 'done': false},
    'them': {'rows': theirs, 'typed': 0, 'done': false, 'here': true},
  };

  test('it starts for both by the clock of the server', () {
    live((time, game, now) {
      expect(game.begun, isFalse);
      sockets.single.tell(hello(now()));
      time.flushMicrotasks();
      expect(game.countdown, isNull);
      expect(game.them.here, isTrue);
      sockets.single.tell({
        'now': now(),
        'starts': now() + 3000,
        'ends': now() + 303000,
      });
      time.flushMicrotasks();
      expect(game.countdown, 3);
      time.elapse(const Duration(milliseconds: 2100));
      expect(game.countdown, 1);
      expect(game.begun, isFalse);
      time.elapse(const Duration(seconds: 1));
      expect(game.begun, isTrue);
      expect(game.played().inMilliseconds, 100);
    });
  });

  test('rows and keys go out, and come in', () {
    live((time, game, now) {
      final s = sockets.single..tell(hello(now(), starts: now() - 1000));
      time.flushMicrotasks();
      game
        ..typed(1)
        ..typed(1)
        ..row(0, 'gyxxg', 'crane')
        // (told again as the game is opened again)
        ..row(0, 'gyxxg', 'crane');
      expect(s.sent, [
        {'typed': 1},
        {'row': 'gyxxg', 'word': 'crane', 'n': 0},
      ]);
      s
        ..tell({
          'them': {
            'rows': ['xxxxx'],
            'typed': 0,
          },
        })
        ..tell({
          'them': {'typed': 2},
        });
      time.flushMicrotasks();
      expect(game.them.rows, ['xxxxx']);
      expect(game.them.typed, 2);
    });
  });

  test('a line that is lost comes back, and what was missed goes', () {
    live((time, game, now) {
      final starts = now() - 1000;
      sockets.single.tell(hello(now(), starts: starts));
      time.flushMicrotasks();
      game.row(0, 'xxxxx', 'moist');
      reach = false;
      sockets.single.lose();
      time.flushMicrotasks();
      expect(game.offline, isTrue);
      final before = game.played();
      game.row(1, 'gxxxx', 'steal');
      time.elapse(const Duration(seconds: 20));
      expect(sockets, hasLength(1));
      // the clock ran on
      expect(game.played() - before, const Duration(seconds: 20));
      reach = true;
      time.elapse(const Duration(seconds: 6));
      final s = sockets.last
        ..tell(hello(now(), starts: starts, mine: ['xxxxx']));
      time.flushMicrotasks();
      expect(game.offline, isFalse);
      expect(s.sent, [
        {'row': 'gxxxx', 'word': 'steal', 'n': 1},
      ]);
    });
  });

  test('a line that does not answer is given up', () {
    live((time, game, now) {
      sockets.single.tell(hello(now()));
      time.elapse(const Duration(seconds: 11));
      expect(sockets.single.sent, ['ping']);
      time.elapse(const Duration(seconds: 12));
      expect(sockets.first.closed, isTrue);
      expect(sockets, hasLength(2));
    });
  });

  test('opened on another device, this one stays away', () {
    live((time, game, now) {
      sockets.single.lose(4000);
      time.elapse(const Duration(seconds: 30));
      expect(game.elsewhere, isTrue);
      expect(sockets, hasLength(1));
    });
  });

  test('the result goes before the word that you are done', () {
    live((time, game, now) {
      final s = sockets.single..tell(hello(now(), starts: now() - 1000));
      time.flushMicrotasks();
      game
        ..ended(['crane', 'slate'], won: true)
        ..recorded({'score': 2, 'skill': 70});
      time.elapse(const Duration(milliseconds: 100));
      expect(results.single, {'id': 'v1', 'score': 2, 'skill': 70});
      expect(s.sent.last, {'done': true});
      s.tell({
        'them': {'done': true},
      });
      time.elapse(const Duration(milliseconds: 100));
      expect(game.versus.others.single.game!.sender.guesses, hasLength(3));
      expect(game.themOver, isTrue);
    });
  });

  test('scores that are slow, or a page left, do not lose the game', () {
    live((time, game, now) {
      sockets.single.tell(hello(now(), starts: now() - 299000));
      time.flushMicrotasks();
      game.ended(['crane'], won: false);
      time.elapse(const Duration(seconds: 4));
      expect(results.single['score'], isNull);
      expect(results.single['game'], {
        'g': ['crane'],
      });
      game.recorded({'score': null, 'skill': 10});
      time.elapse(const Duration(seconds: 1));
      expect(results, hasLength(1));
    });
    results.clear();
    server.sessions['session0'] = 'me';
  });

  test('left right after the last guess, it counts all the same', () {
    live((time, game, now) => game.ended(['slate'], won: true));
    expect(results.single['score'], 1);
  });

  test('the words of a versus are hidden, and read back', () {
    const p = VersusPuzzle(['slate', 'crown'], length: 5, tries: 7);
    expect(p.text, isNot(contains('slate')));
    final q = VersusPuzzle.parse(p.text, GameMode.duo)!;
    expect(q.answers, ['slate', 'crown']);
    expect((q.length, q.tries), (5, 7));
    expect(VersusPuzzle.parse(p.text, GameMode.classic), isNull);
    expect(VersusPuzzle.parse('n=5', GameMode.duo), isNull);
    const e = VersusPuzzle(['12+34=46'], length: 8, tries: 6);
    expect(VersusPuzzle.parse(e.text, GameMode.equations)!.answers, [
      '12+34=46',
    ]);
  });

  test('modes that draw as they go, or never end, are no versus', () {
    for (final live in [false, true]) {
      expect(versusMode(GameMode.blitz, live: live), isFalse);
      expect(versusMode(GameMode.mastermind, live: live), isFalse);
    }
    expect(versusMode(GameMode.liar, live: false), isTrue);
    expect(versusMode(GameMode.liar, live: true), isFalse);
    expect(versusShape(GameMode.duo).tries, triesFor(GameMode.duo, 6));
  });
}
