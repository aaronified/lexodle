import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lexodle/clock.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/merge.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/store.dart';
import 'package:lexodle/sync.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the server keeps for one account.
class Kept {
  int seq = 0, rev = 0;
  final games = <String, (int, Object)>{};
  Object? progress;
}

/// Lexodle's server in memory, with the answers of server/src/index.js.
class FakeServer {
  final accounts = <String, Kept>{};
  final sessions = <String, String>{};
  final asked = <String>[];
  String oldest = '0.0.0';
  bool offline = false, tooOld = false;

  /// Takes the next progress but loses the answer to it.
  bool losesAnswer = false;

  http.Client client() => MockClient((q) async {
    if (offline) throw http.ClientException('no connection');
    if (q.url.path.endsWith('server.json')) {
      return _reply({'server': 'https://sync.example', 'oldest': oldest});
    }
    asked.add('${q.method} ${q.url.path}');
    if (q.url.path == '/v1/signin') {
      final token = jsonDecode(q.body)['idToken'] as String;
      final who =
          jsonDecode(utf8.decode(base64Url.decode(token.split('.')[1])))['sub']
              as String;
      final created = !accounts.containsKey(who);
      accounts.putIfAbsent(who, Kept.new);
      final t = 'session${sessions.length}';
      sessions[t] = who;
      return _reply({'token': t, 'created': created});
    }
    final bearer = q.headers['authorization']?.substring(7);
    final a = accounts[sessions[bearer]];
    if (a == null) return _reply({'error': 'signed_out'}, 401);
    if (tooOld) return _reply({'error': 'update_needed'}, 426);
    switch ('${q.method} ${q.url.path}') {
      case 'POST /v1/signout':
        sessions.remove(bearer);
        return _reply({});
      case 'DELETE /v1/account':
        accounts.remove(sessions[bearer]);
        return _reply({});
      case 'GET /v1/games':
        final after = int.parse(q.url.queryParameters['after']!);
        final all = [
          for (final g in a.games.entries)
            if (g.value.$1 > after) g,
        ]..sort((x, y) => x.value.$1.compareTo(y.value.$1));
        final page = all.take(2).toList(); // (small, so that there are more)
        return _reply({
          'games': [
            for (final g in page) {'id': g.key, 'body': g.value.$2},
          ],
          'next': page.isEmpty ? after : page.last.value.$1,
          'more': all.length > page.length,
        });
      case 'POST /v1/games':
        for (final g in jsonDecode(q.body)['games'] as List) {
          a.games[g['id'] as String] = (++a.seq, g['body'] as Object);
        }
        return _reply({});
      case 'GET /v1/progress':
        return _reply({'rev': a.rev, 'progress': a.progress});
      case 'PUT /v1/progress':
        if (int.parse(q.url.queryParameters['rev']!) != a.rev) {
          return _reply({'error': 'changed'}, 409);
        }
        a
          ..rev += 1
          ..progress = jsonDecode(q.body);
        if (losesAnswer) {
          losesAnswer = false;
          throw http.ClientException('gone');
        }
        return _reply({'rev': a.rev});
    }
    return _reply({'error': 'not_found'}, 404);
  });

  http.Response _reply(Object j, [int status = 200]) =>
      http.Response.bytes(utf8.encode(jsonEncode(j)), status);
}

String idToken(String who) =>
    'a.${base64Url.encode(utf8.encode(jsonEncode({'sub': who})))}.c';

/// A phone: what it holds, and its sync.
class Device {
  Device() {
    state.lex.activated = true;
    sync = Sync(state, wait: Duration.zero);
    addTearDown(sync.dispose);
  }
  final state = AppState();
  late final Sync sync;

  /// Signs in as [who], adding the games here when asked.
  Future<void> signIn([String who = 'me']) async {
    // (the storage of the tests is one for all: this phone starts with its own)
    SharedPreferences.setMockInitialValues({});
    await sync.start();
    final r = await sync.signIn(idToken(who), email: '$who@example.com');
    if (r == SignInResult.askGames) sync.addGames();
    await settle();
  }

  /// Until nothing is under way.
  Future<void> settle() async {
    await Future<void>.delayed(const Duration(milliseconds: 5));
    while (sync.status == SyncStatus.syncing) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  void play(
    int minute, {
    String answer = 'slate',
    bool won = true,
    String daily = '',
  }) {
    final words = ['crane', 'moist', 'pudgy', if (won) answer];
    state.recordHistory(
      lang: 'en',
      mode: GameMode.classic,
      length: 5,
      tries: 6,
      pool: 3000,
      answers: [answer],
      won: won,
      daily: daily,
      now: DateTime.utc(2026, 12, 1, 10, minute),
      guesses: [
        for (var i = 0; i < words.length; i++)
          GuessRow(
            game: 0,
            n: i,
            word: words[i],
            skill: 60,
            before: 9,
            after: 5,
          ),
      ],
    );
    state.stats
      ..played += 1
      ..wins += won ? 1 : 0;
    if (daily.isNotEmpty) {
      state.saveDaily('en', daily, words, won: won);
      state.recordDaily(daily, won ? dailySolved : dailyMissed);
    }
  }

  List<String> get games => [for (final g in state.history.games) gameKey(g)];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeServer server;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    server = FakeServer();
    Sync.clientFactory = server.client;
    TrustedClock.deviceNow = () => DateTime.utc(2026, 12, 2, 12);
  });
  tearDown(() {
    Sync.clientFactory = http.Client.new;
    TrustedClock.reset();
  });

  test('signed out, nothing is asked of the server', () async {
    final d = Device();
    await d.sync.start();
    d.play(1);
    await d.settle();
    expect(d.sync.status, SyncStatus.signedOut);
    expect(server.asked, isEmpty);
  });

  test('the games of a device go to a new account', () async {
    final d = Device();
    d
      ..play(1)
      ..play(2, answer: 'mango', won: false)
      ..play(3, answer: 'tiger');
    await d.signIn();
    expect(d.sync.status, SyncStatus.synced);
    expect(server.accounts['me']!.games.keys, d.games);
    expect(server.accounts['me']!.rev, 1);
  });

  test(
    'a new device gets everything, and a daily is not played twice',
    () async {
      final a = Device(), b = Device();
      a
        ..play(1)
        ..play(2, answer: 'mango')
        ..play(3, answer: 'tiger', daily: '2026-12-01');
      a.state.lex.balance = 70;
      await a.signIn();
      await b.signIn();
      expect(b.sync.status, SyncStatus.synced);
      expect(b.games, a.games);
      expect(b.state.stats.played, 3);
      expect(b.state.lex.balance, 70);
      expect(b.state.dailyLogOf('en'), {'2026-12-01': dailySolved});
      final daily = b.state.dailyFor('en', '2026-12-01')!;
      expect(daily.won, isTrue);
      expect(daily.guesses.last, 'tiger');
      expect(
        b.state.achOf('en')['wins']!.times,
        greaterThan(0),
        reason: 'the achievements come along',
      );
    },
  );

  test('two devices with games both hold all of them', () async {
    final a = Device(), b = Device();
    a
      ..play(1)
      ..play(3, answer: 'tiger');
    b
      ..play(2, answer: 'mango')
      ..play(4, answer: 'joust', won: false)
      ..play(5, answer: 'plumb');
    await a.signIn();
    await b.signIn();
    await a.sync.sync();
    expect(a.games, hasLength(5));
    expect(a.games, b.games);
    for (final d in [a, b]) {
      expect(d.state.stats.played, 5);
      expect(d.state.stats.wins, 4);
      expect(d.sync.status, SyncStatus.synced);
    }
    // and again: nothing is counted twice
    await b.sync.sync();
    await a.sync.sync();
    expect(a.state.stats.played, 5);
  });

  test('a finished game goes at once, with two requests', () async {
    final d = Device();
    await d.signIn();
    server.asked.clear();
    d.play(1);
    expect(d.sync.waitingGames, 1);
    await d.settle();
    expect(server.asked, ['POST /v1/games', 'PUT /v1/progress']);
    expect(d.sync.status, SyncStatus.synced);
  });

  test('when another device was first, both plays are kept', () async {
    final a = Device(), b = Device();
    await a.signIn();
    await b.signIn();
    await a.sync.sync();
    a.play(1);
    await a.settle();
    b.play(2, answer: 'mango'); // (b has not seen the game of a)
    await b.settle();
    expect(b.games, hasLength(2));
    expect(b.state.stats.played, 2);
    await a.sync.sync();
    expect(a.games, b.games);
    expect(a.state.stats.played, 2);
  });

  group('lex', () {
    test('spent on one device is not given back by the other', () async {
      final a = Device(), b = Device();
      a.state.lex.balance = 100;
      a.play(1);
      await a.signIn();
      await b.signIn();
      await a.sync.sync();
      a.state.lex.balance -= 25;
      a.play(2, answer: 'mango');
      await a.settle();
      b.state.lex.balance += 10;
      b.play(3, answer: 'tiger');
      await b.settle();
      expect(b.state.lex.balance, 85);
      await a.sync.sync();
      expect(a.state.lex.balance, 85);
    });

    test('is not counted twice when an answer is lost', () async {
      final d = Device();
      d.state.lex.balance = 50;
      await d.signIn();
      server.losesAnswer = true;
      d.state.lex.balance += 10;
      d.play(1);
      await d.settle();
      expect(d.sync.status, SyncStatus.synced);
      expect(d.state.lex.balance, 60);
      expect(d.state.stats.played, 1);
    });
  });

  test('what others played waits while a page is open', () async {
    final a = Device(), b = Device();
    a.play(1);
    await a.signIn();
    await b.signIn();
    a.play(2, answer: 'mango');
    await a.settle();
    var open = true;
    b.sync.mayJoin = () => !open;
    await b.sync.sync();
    expect(b.games, hasLength(1));
    open = false;
    b.sync.pagesClosed();
    await b.settle();
    expect(b.games, hasLength(2));
  });

  test('where sync stands is kept when the app is closed', () async {
    final d = Device();
    d.play(1);
    await d.signIn();
    server.offline = true;
    d.play(2, answer: 'mango');
    await d.settle();
    expect(d.sync.status, SyncStatus.waiting);
    server.offline = false;
    final again = Sync(d.state, wait: Duration.zero);
    addTearDown(again.dispose);
    await again.start();
    expect(again.status, SyncStatus.synced);
    expect(again.email, 'me@example.com');
    expect(server.accounts['me']!.games, hasLength(2));
  });

  test(
    'a session that ended asks to sign in again, and keeps the games',
    () async {
      final d = Device();
      d.play(1);
      await d.signIn();
      server.sessions.clear();
      d.play(2, answer: 'mango');
      await d.settle();
      expect(d.sync.status, SyncStatus.signInAgain);
      expect(d.games, hasLength(2));
      // (the same account: no question about the games)
      expect(await d.sync.signIn(idToken('me')), SignInResult.done);
      await d.settle();
      expect(d.sync.status, SyncStatus.synced);
      expect(server.accounts['me']!.games, hasLength(2));
      expect(d.state.stats.played, 2);
    },
  );

  test('a version too old for the server must be updated', () async {
    final d = Device();
    await d.signIn();
    server.tooOld = true;
    d.play(1);
    await d.settle();
    expect(d.sync.status, SyncStatus.mustUpdate);
    expect(d.games, hasLength(1));
  });

  test('the page of the site can say so too', () async {
    final d = Device();
    await d.signIn();
    server.oldest = '999.0.0';
    final again = Sync(d.state, wait: Duration.zero);
    addTearDown(again.dispose);
    await again.start();
    expect(again.status, SyncStatus.mustUpdate);
  });

  test(
    'games of someone else are left alone, and the new account goes',
    () async {
      final d = Device();
      d.play(1);
      await d.sync.start();
      expect(await d.sync.signIn(idToken('me')), SignInResult.askGames);
      expect(d.sync.status, SyncStatus.signedOut);
      await d.sync.cancelSignIn();
      expect(server.accounts, isEmpty);
      expect(d.games, hasLength(1));
    },
  );

  test(
    'signing out keeps the games, or clears them once they are safe',
    () async {
      final d = Device();
      d.play(1);
      await d.signIn();
      expect(await d.sync.signOut(), isTrue);
      expect(d.sync.status, SyncStatus.signedOut);
      expect(d.games, hasLength(1));
      expect(server.sessions, isEmpty);

      expect(await d.sync.signIn(idToken('me')), SignInResult.done);
      await d.settle();
      expect(await d.sync.signOut(clear: true), isTrue);
      expect(d.games, isEmpty);
      expect(d.state.stats.played, 0);
      expect(server.accounts['me']!.games, hasLength(1));
    },
  );

  test('deleting the account leaves the games on the device', () async {
    final d = Device();
    d.play(1);
    await d.signIn();
    expect(await d.sync.deleteAccount(), isTrue);
    expect(server.accounts, isEmpty);
    expect(d.sync.status, SyncStatus.signedOut);
    expect(d.games, hasLength(1));
    // and signing in later starts anew
    await d.signIn();
    expect(server.accounts['me']!.games, hasLength(1));
  });
}
