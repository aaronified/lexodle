part of 'multi_game.dart';

/// Saving a game of several boards as it is played, and taking a saved one up again.
extension _MultiGameResume on _MultiGamePageState {
  /// A daily left half played, or finished, comes back as it was, so that
  /// closing the page cannot reroll it. Nothing is recorded again: the game was
  /// counted when it ended.
  /// A daily opened again after it was played shows what it earned, from the
  /// history row kept with it.
  void _loadEarned(String date) {
    try {
      final row = appState.history.dailyRow(
        date,
        widget.bank.language.code,
        mode,
        past: widget.past,
      );
      if (row != null) _loadRow(row);
    } catch (e) {
      appLog.w('game', 'earned: ${e.runtimeType}');
    }
  }

  /// What the history [row] of this game kept: medals and times.
  void _loadRow(GameRow row) {
    try {
      unlocked = earnedFrom(row.earned);
      _carried = const [];
      _earnedPaid = paidFrom(row.earned);
      _earnedHinted = row.hinted;
      _earnedFull = fullFrom(row.earned);
      final ms = row.ms;
      if (ms != null) _timer.restore(ms);
      final limit = widget.limit;
      _timeUp =
          limit != null && !row.won && ms != null && ms >= limit.inMilliseconds;
      // the time of each step, from the rows kept with the game
      final rows = [...appState.history.guessesOf(row.id)]
        ..sort((x, y) => x.n.compareTo(y.n));
      if (rows.length == _stepEnds.length) {
        var t = 0;
        for (var i = 0; i < rows.length; i++) {
          final m = rows[i].ms;
          if (m == null) {
            _stepEnds[i] = null;
          } else {
            t += m;
            _stepEnds[i] = t;
          }
        }
      }
    } catch (e) {
      appLog.w('game', 'earned: ${e.runtimeType}');
    }
  }

  void _resume() {
    final key = _saveKey;
    if (key == null) return;
    final d = _daily;
    final extra = appState.progressFor(key);
    List<String> saved;
    if (d != null && _linkKey != null) {
      // one that has counted opens over: it is not played twice
      if (_counted) {
        final limit = widget.limit;
        _ended = true;
        _timeUp = limit != null && _timer.elapsedMs >= limit.inMilliseconds;
        return;
      }
      // (never the day's own save, played or half played)
      if (extra == null) return;
      try {
        saved = [for (final g in extra['g'] as List) g as String];
      } catch (e) {
        appLog.w('multi', 'saved shared game: ${e.runtimeType}');
        return;
      }
    } else if (d != null) {
      saved =
          appState.dailyFor(widget.bank.language.code, d.date, mode)?.guesses ??
          const [];
    } else {
      // any other game comes back with the words it was drawn with
      final a = extra == null ? null : _savedAnswers(extra);
      if (extra == null ||
          a == null ||
          a.length != mode.boards ||
          a.any((w) => w is! String || w.length != length)) {
        return;
      }
      _reset(answers: [for (final w in a) w as String]);
      saved = [for (final g in extra['g'] ?? []) g as String];
    }
    for (final g in saved) {
      // a damaged save stops the replay rather than breaking the game
      if (_over || g.length != length || !widget.bank.had(g)) {
        break;
      }
      _apply(g, restoring: true);
    }
    // the time of each step, as it was saved
    try {
      final sm = extra?['sm'];
      if (sm is List && sm.length == _stepEnds.length) {
        for (var i = 0; i < sm.length; i++) {
          _stepEnds[i] = sm[i] is int ? sm[i] as int : null;
        }
      }
    } catch (e) {
      appLog.w('multi', 'step times: ${e.runtimeType}');
    }
    if (_over && d != null && _linkKey == null) _loadEarned(d.date);
    if (extra == null) return;
    // the hints bought are back, not paid for again (a finished game shows
    // them on its boards and in its summary)
    final back = hintsFromJson(
      extra['hints'],
      boards: mode.boards,
      length: length,
      letters: _letters,
    );
    if (back.isNotEmpty) {
      _picks
        ..clear()
        ..addAll(back);
      if (!_over || _linkKey != null) {
        _hints = restoreHints(back, guesses: game.guesses.length);
      }
    }
    if (_over) return;
    // the row, its locks and its cursor as they were left
    try {
      final inp = extra['in'];
      if (inp is Map) input.restore(inp.cast<String, dynamic>());
    } catch (e) {
      appLog.w(
        'multi',
        'the saved input could not be restored: ${e.runtimeType}',
      );
    }
  }

  /// The words a game that is not a daily was saved with: hashed (`ah`), or in
  /// plain (`a`) when an older version saved them (they are saved hashed at the
  /// next save). Null when there are none, or one is no longer in the list.
  List<Object?>? _savedAnswers(Map<String, dynamic> extra) {
    try {
      final h = extra['ah'];
      if (h is List) {
        final w = savedAnswersIn(_pool, [for (final x in h) x as String]);
        if (w == null) appLog.w('multi', 'saved answer not in the list');
        return w;
      }
      final a = extra['a'];
      return a is List ? a : null;
    } catch (e) {
      appLog.w('multi', 'saved answers: ${e.runtimeType}');
      return null;
    }
  }

  /// Where this game is kept while it is played, or null when it is not kept (a
  /// practice, a puzzle from a link).
  String? get _saveKey {
    if (widget.practice || widget.replay.isNotEmpty) return null;
    final lang = widget.bank.language.code;
    final link = _linkKey;
    if (link != null) {
      // (a past day's puzzle is kept apart from the day's own save)
      return widget.past ? 'f|$lang|${_daily!.date}|${mode.name}' : 'f|$link';
    }
    final d = _daily;
    if (d != null) {
      if (d.date.isEmpty) return null;
      return 'd|$lang|${d.date}|${mode.name}';
    }
    return 'p|$lang|${mode.name}|$length|$tries';
  }

  /// Keeps the game as it stands, to be resumed; a finished game is not kept.
  void _save() {
    widget.versus?.typed(
      [
        for (var i = 0; i < length; i++)
          if (input.isLetter(i)) i,
      ].length,
    );
    final key = _saveKey;
    if (key == null) return;
    if (_counted) {
      // it opens again from the history; one with no guess made has nothing
      // there, and keeps what it ended with
      if (game.guesses.isEmpty && _over) {
        appState.saveProgress(key, {'g': const <String>[]}, ms: _ms);
      } else {
        appState.clearProgress(key);
      }
      return;
    }
    // (a shared game over but not yet counted is kept whole, to be counted)
    if (_over && _linkKey == null) {
      // a daily keeps the hints bought, to show them on its boards again
      final d = _daily;
      if (d != null && d.date.isNotEmpty && _picks.isNotEmpty) {
        appState.saveProgress(key, {'hints': hintsToJson(_picks)});
      } else {
        appState.clearProgress(key);
      }
      return;
    }
    // the words of a game that is not a daily are kept hashed, so they cannot
    // be read in the saved data; a daily needs none (drawn from the date)
    List<String>? hashed;
    if (_daily == null) {
      try {
        hashed = [for (final b in game.boards) savedAnswerHash(b.answer)];
      } catch (e) {
        appLog.w('multi', 'could not hash the answers: ${e.runtimeType}');
      }
    }
    appState.saveProgress(key, {
      'ah': ?hashed,
      'g': game.guesses,
      'in': input.toJson(),
      if (_picks.isNotEmpty) 'hints': hintsToJson(_picks),
      'sm': _stepEnds,
    }, ms: _timer.elapsedMs);
  }
}
