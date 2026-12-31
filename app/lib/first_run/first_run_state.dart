import 'dart:async';

import 'package:flutter/foundation.dart';

import '../app_log.dart';
import '../google_account.dart';
import '../ladder.dart' show openModes;
import '../language_switch.dart';
import '../main.dart' show appState, appSync;
import '../modes.dart';

/// Small facts the first run shares with the rest of the app.
class FirstRunSignals {
  const FirstRunSignals._();

  /// Set when the first run ends by "i know how lexodle works": Today opens the
  /// choose-dailies sheet once, then clears it.
  static bool chooseDailiesPending = false;

  /// Set when the games of someone who plays elsewhere arrived after they
  /// signed in at the first launch: Today says so until it is closed.
  static final welcomeBack = ValueNotifier(false);

  /// Takes the flag: true once, then false.
  static bool takeChooseDailies() {
    final was = chooseDailiesPending;
    chooseDailiesPending = false;
    return was;
  }
}

/// Whether the first launch opens with signing in: it can be done here, and the
/// player neither did it nor went on without.
bool signInDue() =>
    GoogleAccount.offered && appSync.account == null && !appState.signInSkipped;

/// Someone who has an account signed in at the first launch: once its games are
/// here the app opens, with no lessons, in the language they played last.
void awaitGames() => appSync.onJoined = (games) {
  appSync.onJoined = null;
  // (once the joining is through)
  scheduleMicrotask(() async {
    try {
      final all = appState.history.games;
      if (all.length == games) {
        final last = all.reduce((a, b) => a.at >= b.at ? a : b);
        await switchLanguage(last.lang);
      }
    } catch (e) {
      appLog.w('first-run', 'language not set ${e.runtimeType}');
    }
    FirstRunSignals.welcomeBack.value = true;
    appState.setFirstRunStage(2);
  });
};

/// Whether choosing dailies means anything yet: at least two modes are open.
bool twoModesOpen() {
  final loop = GameMode.loopFor(appState.lang);
  return openModes(appState.level).where(loop.contains).length >= 2;
}

/// Whether the first run is still to be shown: it is not finished, and the
/// player has no history (a veteran never sees it).
bool firstRunDue() =>
    !appState.firstRunDone &&
    appState.stats.played == 0 &&
    !appState.lex.veteran;
