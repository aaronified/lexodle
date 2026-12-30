import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/play_games.dart';
import 'package:lexodle/play_games_ids.dart';
import 'package:lexodle/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('io.github.aaronified.lexodle/google');
  final calls = <MethodCall>[];
  var says = true;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    calls.clear();
    says = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (c) async {
          calls.add(c);
          return c.method == 'playUnlock' ? null : says;
        });
  });

  AppState player() => AppState()
    ..setAchievements(
      {'languages': AchState(times: 1)},
      {
        'en': {'wins': AchState(times: 2), 'played': AchState()},
        'fr': {'wins': AchState(times: 1), 'quick': AchState(times: 1)},
      },
    );
  const ids = {'wins': 'W', 'played': 'P', 'quick': 'Q', 'languages': 'L'};

  test('nothing is started until there are IDs', () async {
    final p = PlayGames(player());
    await p.connect();
    await p.start();
    expect(playGamesIds.isEmpty, !p.offered);
    if (!p.offered) expect(calls, isEmpty);
  });

  test('connecting unlocks what was earned, once, in any language', () async {
    final p = PlayGames(player(), ids: ids);
    addTearDown(p.dispose);
    await p.connect();
    expect([for (final c in calls) c.method], ['playConnect', 'playUnlock']);
    expect(
      (calls.last.arguments as Map)['ids'],
      unorderedEquals(['W', 'Q', 'L']),
    );
    expect(p.unlocked, 3);
    // the next start says nothing again
    calls.clear();
    final next = PlayGames(p.state, ids: ids);
    addTearDown(next.dispose);
    await next.start();
    expect([for (final c in calls) c.method], ['playStart']);
    expect(next.unlocked, 3);
  });

  test('a player who says no is not asked again at the next start', () async {
    says = false;
    final p = PlayGames(player(), ids: ids);
    addTearDown(p.dispose);
    await p.connect();
    expect(p.connected, isFalse);
    calls.clear();
    await PlayGames(p.state, ids: ids).start();
    expect(calls, isEmpty);
  });

  test('every achievement can have one: Play Games takes 400', () {
    expect(achievements.length, lessThanOrEqualTo(400));
    final ours = {for (final a in achievements) a.id};
    expect(playGamesIds.keys.where((id) => !ours.contains(id)), isEmpty);
    // (5 points each, and 2,000 in all)
    expect(achievements.length * 5, lessThanOrEqualTo(2000));
  });
}
