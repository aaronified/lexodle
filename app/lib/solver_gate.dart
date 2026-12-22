import 'package:flutter/material.dart';

import 'app_log.dart';
import 'main.dart';
import 'modes.dart';

/// Keeps the solvers from solving a game in progress on this device, without
/// knowing its answer. A solver works on the full list, from the colours the
/// player enters alone; it only stops when a row entered is a guess of a game
/// not finished yet (a free game kept for resuming, or a daily left half
/// played), in any order and with any colours: the rows then are that game, or
/// a part of it. It then lists no word, counts none and recommends nothing.
///
/// What stops it is the player's own guesses, which the player has seen: it
/// never reads an answer, so what it shows cannot depend on one.
///
/// Nothing here throws: a failure is logged (its type only, never a word) and
/// what was found so far is used, so that at worst the solver is not stopped.
class SolverGate {
  const SolverGate._();

  /// What a stopped solver says instead of its words.
  static const message = 'a game in progress has this guess. finish it first.';

  /// The guesses of every game on this device that is not finished: the free
  /// games kept under `p|language|mode|length|tries`, the games opened
  /// from a link under `f|` (a past day's daily, or any other shared game) and the dailies kept
  /// under `d|language|date|mode`, from their guesses (`g`), and the daily
  /// entries that have no result yet.
  static Set<String> inPlay() {
    final out = <String>{};
    try {
      for (final e in appState.progress.entries) {
        try {
          final k = e.key.split('|');
          if (!const {'p', 'd', 'f'}.contains(k.first)) continue;
          if (k[0] == 'd' && _dailyOver(k)) continue;
          _add(out, e.value['g']);
        } catch (err) {
          appLog.w('solver gate', 'bad saved game: ${err.runtimeType}');
        }
      }
    } catch (err) {
      appLog.w('solver gate', 'could not read saves: ${err.runtimeType}');
    }
    try {
      for (final d in appState.daily.values) {
        if (!d.over) _add(out, d.guesses);
      }
    } catch (err) {
      appLog.w('solver gate', 'could not read dailies: ${err.runtimeType}');
    }
    return out;
  }

  /// Whether any of [rows] is a guess of a game in progress ([inPlay]).
  static bool stops(Iterable<String> rows, Set<String> inPlay) =>
      inPlay.isNotEmpty && rows.any(inPlay.contains);

  /// Whether the daily kept under `d|language|date|mode` has a result.
  static bool _dailyOver(List<String> k) {
    if (k.length < 4) return false;
    final mode = GameMode.values.where((m) => m.name == k[3]).firstOrNull;
    if (mode == null) return false;
    return appState.dailyFor(k[1], k[2], mode)?.over ?? false;
  }

  static void _add(Set<String> out, Object? guesses) {
    if (guesses is! List) return;
    for (final g in guesses) {
      if (g is String && g.isNotEmpty) out.add(g);
    }
  }
}

/// The line a stopped solver shows in place of its result.
class SolverGateNote extends StatelessWidget {
  const SolverGateNote({super.key});

  @override
  Widget build(BuildContext context) => Text(
    SolverGate.message,
    key: const ValueKey('solver-gate'),
    style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 13),
  );
}
