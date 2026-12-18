import 'dart:collection';

import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/clock.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/solver_gate.dart';

/// A progress map that cannot be read.
class _Broken extends MapBase<String, Map<String, dynamic>> {
  @override
  Iterable<MapEntry<String, Map<String, dynamic>>> get entries =>
      throw StateError('broken');
  @override
  Map<String, dynamic>? operator [](Object? key) => null;
  @override
  void operator []=(String key, Map<String, dynamic> value) {}
  @override
  void clear() {}
  @override
  Iterable<String> get keys => const [];
  @override
  Map<String, dynamic>? remove(Object? key) => null;
}

void main() {
  late String today;

  setUp(() {
    dailyClock = () => DateTime.utc(2026, 11, 14, 12);
    today = dailyDate();
    appState.progress = {};
    appState.daily.clear();
  });
  tearDown(() => dailyClock = TrustedClock.now);

  test('the guesses of every saved free game are in play, never answers', () {
    appState.progress['p|en|classic|5|6'] = {
      'a': 'crane',
      'g': ['slate', 'moist'],
    };
    appState.progress['p|fr|quartet|5|9'] = {
      'a': ['amour', 'brick', 'mount', 'ghost'],
      'g': ['salut'],
    };
    appState.progress['p|en|equations|8|5'] = {
      'g': ['12+18=30'],
    };
    appState.progress['p|en|mastermind|5|0'] = {
      'g': ['plumb'],
    };
    // a save with no guesses yet adds nothing
    appState.progress['p|en|blind|5|10'] = {'a': 'ghost'};
    expect(SolverGate.inPlay(), {
      'slate',
      'moist',
      'salut',
      '12+18=30',
      'plumb',
    });
  });

  test('an unfinished daily is in play, a finished one is not', () {
    appState.saveDaily('en', today, ['crane', 'slate']);
    appState.saveDaily(
      'en',
      today,
      ['brick'],
      won: true,
      mode: GameMode.lockdown,
    );
    appState.saveDaily('fr', today, ['amour'], mode: GameMode.relay);
    expect(SolverGate.inPlay(), {'crane', 'slate', 'amour'});
  });

  test('a daily kept in progress counts only while it has no result', () {
    appState.progress['d|en|$today|blind'] = {
      'g': ['ghost'],
    };
    expect(SolverGate.inPlay(), {'ghost'});
    appState.saveDaily(
      'en',
      today,
      ['ghost'],
      won: false,
      mode: GameMode.blind,
    );
    expect(SolverGate.inPlay(), isEmpty);
    // a finished blind daily keeps its colours, not its guesses
    appState.progress['d|en|$today|blind'] = {'p': const []};
    expect(SolverGate.inPlay(), isEmpty);
  });

  test('stops: an exact match, a prefix, any order, an extension', () {
    const live = {'crane', 'slate', 'moist'};
    expect(SolverGate.stops(['crane', 'slate', 'moist'], live), isTrue);
    expect(SolverGate.stops(['crane'], live), isTrue);
    expect(SolverGate.stops(['crane', 'slate'], live), isTrue);
    expect(SolverGate.stops(['slate', 'crane'], live), isTrue);
    expect(
      SolverGate.stops(['crane', 'slate', 'moist', 'brick'], live),
      isTrue,
    );
    expect(SolverGate.stops(['brick', 'moist'], live), isTrue);
  });

  test('stops: not for unrelated rows, nor with nothing in play', () {
    const live = {'crane', 'slate'};
    expect(SolverGate.stops(const [], live), isFalse);
    expect(SolverGate.stops(['brick', 'mount'], live), isFalse);
    expect(SolverGate.stops(['crane'], const {}), isFalse);
  });

  test('a bad save is skipped, a broken store never throws', () {
    appState.progress['p|en|classic|5|6'] = {'g': 'not a list'};
    appState.progress['p|en|classic|4|6'] = {
      'g': [1, 'cafe', null],
    };
    appState.progress['x|other'] = {
      'g': ['nope'],
    };
    expect(SolverGate.inPlay(), {'cafe'});
    appState.saveDaily('en', today, ['crane']);
    appState.progress = _Broken();
    // the dailies are still found when the saved games cannot be read
    expect(SolverGate.inPlay(), {'crane'});
  });
}
