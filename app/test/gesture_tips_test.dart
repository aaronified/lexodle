import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/gesture_tips.dart';

void main() {
  const all = {...Gesture.values};

  /// Plays [n] games with no tip shown, used or dismissed in them.
  void play(GestureTips t, int n) {
    for (var i = 0; i < n; i++) {
      t.endGame();
    }
  }

  test('a new player gets the first gesture\'s tip, counted once', () {
    final t = GestureTips();
    final r = t.pick(all);
    expect(r.tip, Gesture.lockTile);
    expect(r.changed, isTrue);
    expect(t.counts[Gesture.lockTile]!.shown, 1);
    expect(t.lastTipGame, 0);
    // asked again in the same game: the same tip, not counted again
    final again = t.pick(all);
    expect(again.tip, Gesture.lockTile);
    expect(again.changed, isFalse);
    expect(t.counts[Gesture.lockTile]!.shown, 1);
  });

  test('only the gestures the game offers are taught', () {
    final t = GestureTips();
    expect(
      t.pick({Gesture.spaceDrag, Gesture.holdHint}).tip,
      Gesture.spaceDrag,
    );
    expect(GestureTips().pick(const {}).tip, isNull);
  });

  test('a used gesture puts its tip away, and no other comes that game', () {
    final t = GestureTips();
    expect(t.pick(all).tip, Gesture.lockTile);
    t.used(Gesture.lockTile);
    expect(t.current, isNull);
    expect(t.pick(all).tip, isNull);
  });

  test('"got it" puts the tip away too', () {
    final t = GestureTips();
    t.pick(all);
    t.dismissed(Gesture.lockTile);
    expect(t.pick(all).tip, isNull);
  });

  test('two games with no tip between two tips', () {
    final t = GestureTips();
    expect(t.pick(all).tip, Gesture.lockTile);
    t.used(Gesture.lockTile);
    play(t, 1);
    expect(t.pick(all).tip, isNull);
    play(t, 1);
    expect(t.pick(all).tip, isNull);
    play(t, 1);
    // game 3: games 1 and 2 had none
    expect(t.pick(all).tip, Gesture.lockGreens);
  });

  test('a tip left showing stays for its game only', () {
    final t = GestureTips();
    expect(t.pick(all).tip, Gesture.lockTile);
    play(t, 1);
    expect(t.current, isNull);
    expect(t.pick(all).tip, isNull);
  });

  test('a gesture used in the last 10 games is not taught', () {
    final t = GestureTips();
    for (final g in Gesture.values) {
      t.used(g);
    }
    play(t, 10);
    // used in game 0, now game 10: game 0 is one of the last 10
    expect(t.due(Gesture.lockTile), isFalse);
    expect(t.pick(all).tip, isNull);
    play(t, 1);
    expect(t.due(Gesture.lockTile), isTrue);
    expect(t.pick(all).tip, Gesture.lockTile);
  });

  test('a tip dismissed in the last 10 games is not shown', () {
    final t = GestureTips();
    t.dismissed(Gesture.lockTile);
    play(t, 5);
    expect(t.due(Gesture.lockTile), isFalse);
    // the next gesture is taught instead
    expect(t.pick(all).tip, Gesture.lockGreens);
    play(t, 6);
    expect(t.due(Gesture.lockTile), isTrue);
  });

  test('used long ago but dismissed of late: not due', () {
    final t = GestureTips();
    t.used(Gesture.swipeClear);
    play(t, 20);
    t.dismissed(Gesture.swipeClear);
    play(t, 3);
    expect(t.due(Gesture.swipeClear), isFalse);
  });

  test('after 3 showings the gap is 25 games', () {
    final t = GestureTips();
    t.counts[Gesture.lockTile]!.shown = 3;
    t.dismissed(Gesture.lockTile);
    play(t, 25);
    expect(t.due(Gesture.lockTile), isFalse);
    play(t, 1);
    expect(t.due(Gesture.lockTile), isTrue);
    // with two showings the gap is still 10
    final u = GestureTips();
    u.counts[Gesture.lockTile]!.shown = 2;
    u.dismissed(Gesture.lockTile);
    play(u, 11);
    expect(u.due(Gesture.lockTile), isTrue);
  });

  test('never more than one tip, and every gesture has its turn', () {
    final t = GestureTips();
    final seen = <Gesture>[];
    for (var game = 0; game < 40; game++) {
      final r = t.pick(all);
      if (r.tip != null) {
        seen.add(r.tip!);
        t.dismissed(r.tip!);
      }
      t.endGame();
    }
    // a tip every third game, each gesture once before any comes again
    expect(seen.take(6).toList(), Gesture.values);
    expect(seen.length, 14);
  });

  test('the least shown due tip comes first', () {
    final t = GestureTips();
    t.counts[Gesture.lockTile]!.shown = 2;
    t.counts[Gesture.lockGreens]!.shown = 1;
    expect(
      t.pick({Gesture.lockTile, Gesture.lockGreens}).tip,
      Gesture.lockGreens,
    );
  });

  test('kept and read back as JSON', () {
    final t = GestureTips();
    t.pick(all);
    t.used(Gesture.spaceDrag);
    play(t, 4);
    t.dismissed(Gesture.holdHint);
    final back = GestureTips.fromJson(jsonDecode(jsonEncode(t.toJson())));
    expect(back.games, 4);
    expect(back.lastTipGame, 0);
    expect(back.tip, Gesture.lockTile);
    expect(back.counts[Gesture.lockTile]!.shown, 1);
    expect(back.counts[Gesture.spaceDrag]!.lastUsed, 0);
    expect(back.counts[Gesture.holdHint]!.lastDismissed, 4);
  });

  test('a tip shown is back after a restart within its game', () {
    final t = GestureTips();
    t.pick(all);
    final back = GestureTips.fromJson(jsonDecode(jsonEncode(t.toJson())));
    final r = back.pick(all);
    expect(r.tip, Gesture.lockTile);
    expect(r.changed, isFalse);
    expect(back.counts[Gesture.lockTile]!.shown, 1);
  });

  test('anything unreadable is a new player', () {
    for (final bad in [
      null,
      'x',
      42,
      {'games': -3, 'lastTip': 'a', 'tip': 'nope', 'g': 7},
      {
        'games': 2,
        'lastTip': 9,
        'g': {
          'lockTile': [1, 2],
          'swipeClear': ['a', 1, 2],
        },
      },
    ]) {
      final t = GestureTips.fromJson(bad);
      expect(t.lastTipGame, -1);
      expect(t.tip, isNull);
      for (final c in t.counts.values) {
        expect(c.shown, 0);
        expect(c.lastUsed, -1);
        expect(c.lastDismissed, -1);
      }
    }
  });

  test('every gesture has its line; the long press is an extra', () {
    for (final g in Gesture.values) {
      expect(tipText(g), isNotEmpty);
    }
    expect(
      tipText(Gesture.lockGreens),
      'tip · double tap a right place to lock it',
    );
    expect(tipText(Gesture.lockGreens, blind: true), contains('counts'));
    expect(tipText(Gesture.longPressKey), startsWith('an extra'));
  });
}
