import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:lexodle/server_cache.dart';
import 'package:lexodle/sync.dart' show ServerRefused;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var ahead = Duration.zero;
  void later(Duration d) => ahead += d;
  const window = Duration(minutes: 10);

  /// How often the server was asked.
  var asks = 0;
  Future<Map> ask() async {
    asks++;
    return {'n': asks};
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ahead = Duration.zero;
    asks = 0;
    ServerCache.now = () => DateTime.now().add(ahead);
    addTearDown(() => ServerCache.now = DateTime.now);
  });

  Future<ServerCache> started([String? account = 'me']) async {
    final c = ServerCache();
    await c.start();
    c.account(account);
    return c;
  }

  test('an answer is kept for its window, and asked for again after', () async {
    final c = await started();
    expect(c.read('a'), isNull);
    expect((await c.load('a', window, ask)).$1, Served.got);
    expect((await c.load('a', window, ask)).$1, Served.fresh);
    expect(asks, 1);
    expect(c.read('a'), {'n': 1});
    later(const Duration(minutes: 9));
    await c.load('a', window, ask);
    expect(asks, 1);
    later(const Duration(minutes: 2));
    await c.load('a', window, ask);
    expect(asks, 2);
    expect(c.read('a'), {'n': 2});
  });

  test('all who ask at once share one request', () async {
    final c = await started();
    await Future.wait([for (var i = 0; i < 5; i++) c.load('a', window, ask)]);
    await Future.wait([c.load('a', window, ask), c.load('b', window, ask)]);
    expect(asks, 2);
  });

  test('it is kept when the app is closed, for the same account', () async {
    final c = await started();
    await c.load('a', window, ask);
    await Future<void>.delayed(Duration.zero);
    final again = await started();
    expect(again.read('a'), {'n': 1});
    expect((await again.load('a', window, ask)).$1, Served.fresh);
    expect(asks, 1);
    // (what is older than a day is dropped at the start)
    later(const Duration(hours: 25));
    expect((await started()).read('a'), isNull);
    // and nothing of it is left for another account, or with nobody signed in
    ahead = Duration.zero;
    await c.load('b', window, ask);
    await Future<void>.delayed(Duration.zero);
    final other = await started('you');
    expect(other.read('b'), isNull);
    await Future<void>.delayed(Duration.zero);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys().where((k) => k.startsWith('served|')), isEmpty);
  });

  test('an answer on its way is not kept for the next account', () async {
    final c = await started();
    final asked = c.load('a', window, ask);
    c.account('you');
    await asked;
    expect(c.read('a'), isNull);
  });

  test(
    'with no answer the last one stays, and it waits longer each time',
    () async {
      final c = await started();
      await c.load('a', window, ask);
      later(const Duration(minutes: 11));
      var tries = 0;
      Future<Map> fail() async {
        tries++;
        throw http.ClientException('no connection');
      }

      expect((await c.load('a', window, fail)).$1, Served.failed);
      expect(c.read('a'), {'n': 1});
      // 15 s, 30 s, 1, 2, then 5 minutes
      final waits = [15, 30, 60, 120, 300, 300];
      for (final (i, wait) in waits.indexed) {
        later(Duration(seconds: wait - 1));
        await c.load('a', window, fail);
        expect(tries, i + 1, reason: 'before $wait s');
        later(const Duration(seconds: 2));
        await c.load('a', window, fail);
        expect(tries, i + 2, reason: 'after $wait s');
      }
      // an answer ends the waiting
      later(const Duration(minutes: 6));
      expect((await c.load('a', window, ask)).$1, Served.got);
      later(const Duration(minutes: 11));
      await c.load('a', window, fail);
      later(const Duration(seconds: 16));
      await c.load('a', window, ask);
      expect(asks, 3);
    },
  );

  test('a no that will not change is kept like an answer', () async {
    final c = await started();
    var tries = 0;
    Future<Map> refuse() async {
      tries++;
      throw const ServerRefused(403, 'not_finished');
    }

    expect((await c.load('a', window, refuse)).$1, Served.refused);
    expect((await c.load('a', window, refuse)).$1, Served.refused);
    expect((tries, c.refused('a')), (1, true));
    // until what it depends on changed
    c.stale('a');
    expect(c.refused('a'), isFalse);
    expect((await c.load('a', window, ask)).$1, Served.got);
  });

  test('what is marked stale is asked for at the next look, once', () async {
    final c = await started();
    await c.load('board|en|classic|1', window, ask);
    await c.load('board|en|duo|1', window, ask);
    c.stale('board|en|classic|');
    // (still there to show meanwhile)
    expect(c.read('board|en|classic|1'), {'n': 1});
    expect(c.due('board|en|classic|1', window), isTrue);
    expect(c.due('board|en|duo|1', window), isFalse);
    // (also when the app is closed before that look)
    await Future<void>.delayed(Duration.zero);
    final again = await started();
    expect(again.read('board|en|classic|1'), isNull);
    expect(again.read('board|en|duo|1'), isNotNull);
    await c.load('board|en|classic|1', window, ask);
    await c.load('board|en|classic|1', window, ask);
    expect(asks, 3);
  });

  test('an answer on its way when it is marked stale is asked anew', () async {
    final c = await started();
    final gates = [Completer<void>(), Completer<void>()];
    Future<Map> slow() async {
      final n = asks++;
      await gates[n].future;
      if (n == 0) return {'friends': 'before'};
      return {'friends': 'after'};
    }

    final first = c.load('board|a', window, slow);
    c.stale('board|');
    // (one who asks now does not wait for the old one)
    final second = c.load('board|a', window, slow);
    expect(asks, 2);
    gates[0].complete();
    await Future<void>.delayed(Duration.zero);
    expect(c.read('board|a'), isNull);
    gates[1].complete();
    expect((await first).$1, Served.got);
    expect((await second).$1, Served.got);
    expect(c.read('board|a'), {'friends': 'after'});
    expect((await c.load('board|a', window, slow)).$1, Served.fresh);
    expect(asks, 2);
  });

  test('a no on its way when it is marked stale is not kept', () async {
    final c = await started();
    final gate = Completer<void>();
    var tries = 0;
    Future<Map> slow() async {
      if (tries++ > 0) return {'n': 1};
      await gate.future;
      throw const ServerRefused(403, 'not_finished');
    }

    final asked = c.load('a', window, slow);
    c.stale('a');
    gate.complete();
    expect((await asked).$1, Served.got);
    expect(tries, 2);
    expect(c.read('a'), {'n': 1});
  });

  test('a busy server is not asked again at once after stale', () async {
    final c = await started();
    final gate = Completer<void>();
    final asked = c.load('a', window, () async {
      asks++;
      await gate.future;
      throw const ServerRefused(429, 'later');
    });
    c.stale('a');
    gate.complete();
    expect((await asked).$1, Served.failed);
    expect(asks, 1);
  });

  test('only so many are kept, the ones asked longest ago go', () async {
    final c = await started();
    for (var i = 0; i < 14; i++) {
      await c.load('board|$i', window, ask);
    }
    expect(c.read('board|0'), isNull);
    expect(c.read('board|1'), isNull);
    expect(c.read('board|2'), isNotNull);
    for (var i = 0; i < 40; i++) {
      await c.load('other|$i', window, ask);
    }
    expect(c.read('board|13'), isNull);
    expect(c.read('other|0'), isNotNull);
    await Future<void>.delayed(Duration.zero);
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getKeys().where((k) => k.startsWith('served|')),
      hasLength(40),
    );
  });

  test('what was kept and cannot be read is an empty cache', () async {
    SharedPreferences.setMockInitialValues({
      'served': '{"account":"me","keys":["a","b"]}',
      'served|a': 'not json',
      'served|b':
          '{"at":${DateTime.now().millisecondsSinceEpoch},"answer":{"n":7}}',
    });
    final c = await started();
    expect(c.read('a'), isNull);
    expect(c.read('b'), {'n': 7});
    SharedPreferences.setMockInitialValues({'served': 'not json'});
    expect((await started()).read('b'), isNull);
  });

  test('the windows are from a minute to a day', () {
    addTearDown(() => Fresh.read(null));
    Fresh.read({'board': 300, 'today': 0.2, 'slow': 1e9, 'sync': 'soon'});
    expect(
      (Fresh.board, Fresh.today, Fresh.slow, Fresh.sync, Fresh.boardDays),
      (
        const Duration(minutes: 300),
        const Duration(minutes: 1),
        const Duration(days: 1),
        const Duration(minutes: 2),
        const Duration(minutes: 60),
      ),
    );
    Fresh.read('nonsense');
    expect(Fresh.board, const Duration(minutes: 10));
  });
}
