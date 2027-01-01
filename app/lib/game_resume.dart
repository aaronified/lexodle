part of 'game.dart';

/// Saving a game as it is played, and taking a saved one up again.
extension _GameResume on _GamePageState {
  /// A daily left half played, or finished, comes back as it was, so that
  /// closing the page cannot reroll it. Nothing is recorded again: the game was
  /// counted when it ended.
  void _resume() {
    final key = _saveKey;
    if (key == null) return;
    final d = _daily;
    final extra = appState.progressFor(key);
    List<String> saved;
    List<List<Mark>>? savedMarks;
    DailyEntry? entry;
    if (d != null && _linkKey != null) {
      // one that has counted opens over: it is not played twice
      if (_counted) {
        _resumeCounted(extra);
        return;
      }
      // (never the day's own save, played or half played)
      if (extra == null) return;
      try {
        saved = [for (final g in extra['g'] as List) g as String];
      } catch (e) {
        appLog.w('game', 'saved shared game: ${e.runtimeType}');
        return;
      }
      // (a rescue has no limit either, but its colours are the word's own)
      if (mastermind) {
        savedMarks = _savedMarks(extra, saved.length);
        if (savedMarks == null) return;
      }
    } else if (d != null) {
      entry = appState.dailyFor(widget.bank.language.code, d.date, mode);
      saved = entry?.guesses ?? const [];
    } else {
      // any other game comes back with the answer it was drawn with
      if (extra == null) return;
      saved = [for (final g in extra['g'] ?? []) g as String];
      if (mastermind) {
        // the mastermind has no answer to come back to: what it said to each
        // guess is what is kept
        savedMarks = _savedMarks(extra, saved.length);
        if (savedMarks == null) return;
      } else {
        final a = _savedAnswer(extra);
        if (a == null || a.length != length) return;
        answer = a;
        if (rescue) _open(_savedGiven(extra));
      }
    }
    for (final (i, g) in saved.indexed) {
      // a damaged save stops the replay rather than breaking the game
      if (over || g.length != length || !widget.bank.had(g)) break;
      _apply(g, restoring: true, given: savedMarks?[i]);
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
      appLog.w('game', 'step times: ${e.runtimeType}');
    }
    // the hearts lost to words that are not in the list are not in the guesses
    final left = entry?.hearts ?? extra?['h'];
    if (lockdown && left is int && left >= 0 && left <= heartsTotal) {
      hearts = left;
    }
    if (lockdown) {
      try {
        _refused.addAll([for (final w in extra?['x'] ?? []) w as String]);
      } catch (e) {
        appLog.w('game', 'saved refused words: ${e.runtimeType}');
      }
    }
    // a shared lockdown can be over with tries to spare, and not yet counted
    if (_linkKey != null && lockdown && hearts == 0) over = true;
    // a lockdown daily can be over with tries to spare: no hearts left
    if (!over && entry != null && entry.over) {
      over = true;
      won = entry.won ?? false;
    } else if (over && _limitedDaily && entry != null && entry.over) {
      // a mastermind daily played before it had a limit may have run past it:
      // the replay stops at the limit, the result stays as it was stored
      won = entry.won ?? won;
    }
    if (over && d != null && _linkKey == null) _loadEarned(d.date);
    // a finished blind daily shows the colours it was left with
    if (over && blind && extra != null) _restoreColours(extra);
    if (extra == null) return;
    // the hints bought are back, not paid for again (a finished game shows
    // them on its board and in its summary)
    final back = hintsFromJson(
      extra['hints'],
      boards: 1,
      length: length,
      letters: _letters,
    );
    if (back.isNotEmpty) {
      _picks
        ..clear()
        ..addAll(back);
      if (!over || _linkKey != null) {
        _hints = restoreHints(back, guesses: guesses.length);
      }
    }
    if (over) return;
    // the row, its locks and a blind game's colours as they were left
    _restoreColours(extra, row: true);
  }

  /// What a mastermind said to each of its [n] guesses, as saved; null when it
  /// cannot be read.
  List<List<Mark>>? _savedMarks(Map<String, dynamic> extra, int n) {
    try {
      final out = [
        for (final row in extra['m'] as List)
          [for (final i in row as List) Mark.values[i as int]],
      ];
      return out.length == n && out.every((r) => r.length == length)
          ? out
          : null;
    } catch (e) {
      appLog.w('game', 'saved replies: ${e.runtimeType}');
      return null;
    }
  }

  /// Opens a shared game that has counted and has no history row to show (it
  /// was lost before any guess, or its row is gone): over, with its word.
  void _resumeCounted(Map<String, dynamic>? extra) {
    over = true;
    if (answer.isEmpty && eligible.isNotEmpty) answer = _settled;
    final left = extra?['h'];
    hearts = left is int && left >= 0 && left <= heartsTotal ? left : 0;
    final limit = widget.limit;
    _timeUp = limit != null && _timer.elapsedMs >= limit.inMilliseconds;
  }

  /// Puts back a blind game's colours (the pencil and the notes), and with
  /// [row] the typed row with its locks.
  void _restoreColours(Map<String, dynamic> extra, {bool row = false}) {
    try {
      final inp = extra['in'];
      if (row && inp is Map) input.restore(inp.cast<String, dynamic>());
      final pen = extra['p'];
      if (pen is Map) pencil.restore(pen.cast<String, dynamic>());
      final n = extra['n'];
      if (n is List && n.length == notes.length) {
        for (var r = 0; r < notes.length; r++) {
          final cells = n[r] as List;
          if (cells.length != length) continue;
          for (var i = 0; i < length; i++) {
            final v = cells[i] as int;
            notes[r][i] = v < 0 ? null : Mark.values[v];
          }
        }
      }
    } catch (e) {
      appLog.w(
        'game',
        'the saved notes could not be restored: ${e.runtimeType}',
      );
    }
  }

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

  /// The answer a game that is not a daily was saved with: hashed (`ah`), or in
  /// plain (`a`) when an older version saved it (it is saved hashed at the next
  /// save). Null when there is none, or its word is no longer in the list.
  String? _savedAnswer(Map<String, dynamic> extra) {
    try {
      final h = extra['ah'];
      if (h is String) {
        final w = savedAnswersIn(_pool, [h])?.first;
        if (w == null) appLog.w('game', 'saved answer not in the list');
        return w;
      }
      final a = extra['a'];
      return a is String ? a : null;
    } catch (e) {
      appLog.w('game', 'saved answer: ${e.runtimeType}');
      return null;
    }
  }

  /// The words a rescue that is not a daily was saved with. When they cannot be
  /// read, they are worked out from the answer: the ones drawn for the word
  /// this game was about to have must not stay on its board.
  List<String> _savedGiven(Map<String, dynamic> extra) {
    try {
      final words = [for (final w in extra['o'] as List) w as String];
      if (words.isNotEmpty && words.every((w) => w.length == length)) {
        return words;
      }
    } catch (e) {
      appLog.w('game', 'saved given words: ${e.runtimeType}');
    }
    return rescueOf(widget.bank, answer);
  }

  /// Where this game is kept while it is played, or null when it is not kept (a
  /// practice, a puzzle from a link).
  String? get _saveKey {
    if (widget.practice ||
        (widget.chosen && _linkKey == null) ||
        widget.replay.isNotEmpty) {
      return null;
    }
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
    return 'p|$lang|${mode.name}|$length|$tries${largest ? '|L' : ''}';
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
      if (guesses.isEmpty && over) {
        appState.saveProgress(key, {
          'g': const <String>[],
          'h': hearts,
        }, ms: _ms);
      } else {
        appState.clearProgress(key);
      }
      return;
    }
    // (a shared game over but not yet counted is kept whole, to be counted)
    if (over && _linkKey == null) {
      // a blind daily keeps the colours the player pencilled, to show again
      // when the day is opened later (nothing else of it is kept)
      final d = _daily;
      // a daily also keeps the hints bought, to show them on the board again
      if (blind && d != null && d.date.isNotEmpty) {
        appState.saveProgress(key, {
          'p': pencil.toJson(),
          'n': _notesJson(),
          if (_picks.isNotEmpty) 'hints': hintsToJson(_picks),
        });
      } else if (d != null && d.date.isNotEmpty && _picks.isNotEmpty) {
        appState.saveProgress(key, {'hints': hintsToJson(_picks)});
      } else {
        appState.clearProgress(key);
      }
      return;
    }
    // the answer of a game that is not a daily is kept hashed, so it cannot be
    // read in the saved data; a daily needs none (it is drawn from the date)
    String? hashed;
    if (_daily == null && !mastermind) {
      try {
        hashed = savedAnswerHash(answer);
      } catch (e) {
        appLog.w('game', 'could not hash the answer: ${e.runtimeType}');
      }
    }
    appState.saveProgress(key, {
      'ah': ?hashed,
      'g': guesses,
      if (_given.isNotEmpty) 'o': _given,
      'h': hearts,
      if (_refused.isNotEmpty) 'x': _refused.toList(),
      if (mastermind)
        'm': [
          for (final r in marks) [for (final m in r) m.index],
        ],
      'in': input.toJson(),
      'p': pencil.toJson(),
      // the hints bought, so a resumed game keeps them (and is not charged again)
      if (_picks.isNotEmpty) 'hints': hintsToJson(_picks),
      'n': _notesJson(),
      'sm': _stepEnds,
    }, ms: _timer.elapsedMs);
  }

  List<List<int>> _notesJson() => [
    for (final row in notes) [for (final m in row) m?.index ?? -1],
  ];
}
