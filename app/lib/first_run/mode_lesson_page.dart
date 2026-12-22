import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_log.dart';
import '../blind_pencil.dart';
import '../equations.dart';
import '../game_header.dart';
import '../geography.dart';
import '../guess_input.dart';
import '../hearts.dart';
import '../keyboard.dart';
import '../logic.dart';
import '../main.dart' show appState;
import '../modes.dart';
import '../ui.dart';
import '../words.dart';
import 'first_game_engine.dart';
import 'first_game_page.dart';
import 'lesson_boards.dart';
import 'lesson_game.dart';

/// What a lesson plays on: the language (for the flag and the keys), the keys,
/// and the engine over the words (the equations, or the places, of the mode).
class LessonBank {
  const LessonBank(this.language, this.letters, this.engine);
  final Language language;
  final Set<String> letters;
  final FirstGameEngine engine;
}

/// Loads what the lesson of [mode] plays on: five-letter words of the chosen
/// language (English when it has none), the equations of eight tiles, or the
/// five-letter places (English only).
Future<LessonBank> loadLessonBank(GameMode mode) async {
  final langs = await WordBank.languages();
  final en = langs.firstWhere((l) => l.code == 'en');
  var pick = en;
  if (mode != GameMode.themed) {
    for (final l in langs) {
      if (l.code == appState.lang &&
          (mode.isEquations || l.lengths.contains(5))) {
        pick = l;
      }
    }
  }
  final WordBank bank;
  final int length;
  if (mode.isEquations) {
    bank = await Equations.load(pick);
    length = 8;
  } else if (mode == GameMode.themed) {
    bank = await Geography.load(en);
    length = 5;
  } else {
    bank = await WordBank.load(pick);
    length = 5;
  }
  var words = bank.guessable(length);
  if (words.isEmpty) throw StateError('no words');
  var pool = words.length;
  if (mode.isEquations) {
    // the list is in order of its numbers: spread the draw over all of it
    final n = words.length;
    if (n % 7919 != 0) {
      words = [for (var i = 0; i < n; i++) words[(i * 7919) % n]];
    }
    pool = n;
  }
  return LessonBank(
    pick,
    bank.letters(length),
    FirstGameEngine(words, poolSize: pool),
  );
}

/// A mode lesson: a short guided game of [mode] that explains its rules and its
/// screen, one quiet line at a time. It is about how to play the mode (the
/// Learn drills are about playing better). It looks like the real game screen
/// of the mode, with no guess count and no tries limit. Finishing it marks the
/// mode taught and calls [onDone] once; the X calls [onDone] once too, without
/// marking. Before the end, "got it" only hides the tip shown (and marks the
/// mode taught): the lesson goes on. Nothing else is saved.
class ModeLessonPage extends StatefulWidget {
  const ModeLessonPage({super.key, required this.mode, required this.onDone});

  final GameMode mode;
  final VoidCallback onDone;

  @override
  State<ModeLessonPage> createState() => _ModeLessonPageState();
}

class _ModeLessonPageState extends State<ModeLessonPage> {
  LessonBank? _bank;
  LessonGame? _game;
  bool _failed = false;
  bool _ended = false;
  bool _kbSeen = false;

  GuessInput? _input;
  final _focus = FocusNode();
  final _shift = ShiftTap();

  String _message = '';
  String? _invalid;

  /// Whether that word had been refused before, so it cost nothing this time.
  bool _refusedBefore = false;
  LetterFix? _fix;
  String _fixTried = '';
  bool _fixLearned = false;

  /// The tip "got it" hid; a new tip shows again.
  String? _dismissed;

  /// The blind lesson's line about the dots the board shows, chosen when they
  /// appear (`{dot}` stands for the colour of a settled dot, named at build),
  /// and the tile under it that shows the dot explained.
  String? _dotLine;
  ({String ch, Mark? mark, bool helper, Mark? seen})? _dotExample;

  /// What the blind lesson has explained: the settled tiles (row, place), and
  /// the colours of the dots on plain tiles.
  final _taughtTiles = <(int, int)>{};
  final _taughtSeen = <Mark>{};

  GameMode get _mode => widget.mode;

  @override
  void initState() {
    super.initState();
    if (_mode != GameMode.classic) _load();
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final bank = await loadLessonBank(_mode);
      if (!mounted) return;
      final game = LessonGame(_mode, bank.engine);
      setState(() {
        _bank = bank;
        _game = game;
        _input = GuessInput(game.length);
      });
    } catch (e) {
      appLog.w('lesson', 'could not load the words: ${e.runtimeType}');
      if (mounted) setState(() => _failed = true);
    }
  }

  void _guard(String what, void Function() f) {
    try {
      f();
    } catch (e) {
      appLog.w('lesson', 'could not $what: ${e.runtimeType}');
    }
  }

  /// Ends the lesson once: [taught] marks the mode, then [ModeLessonPage.onDone].
  void _end({required bool taught}) {
    if (_ended) return;
    _ended = true;
    if (taught) {
      try {
        appState.markTaught(_mode);
      } catch (e) {
        appLog.w('lesson', 'could not mark it taught: ${e.runtimeType}');
      }
    }
    try {
      widget.onDone();
    } catch (e) {
      appLog.w('lesson', 'could not finish: ${e.runtimeType}');
    }
  }

  void _clearNotes() {
    _message = '';
    _invalid = null;
    _fix = null;
    _fixTried = '';
  }

  bool get _usesFix => _mode == GameMode.blind || _mode == GameMode.mastermind;

  // --- input ---

  void _type(String ch) => _guard('type', () {
    final g = _game, input = _input;
    if (g == null || input == null || g.done) return;
    setState(() {
      _clearNotes();
      input.type(
        _mode.isEquations && ch != GuessInput.blank
            ? typedEquationChar(ch)
            : ch,
        _bank!.letters,
      );
    });
  });

  void _back() => _guard('delete', () {
    final g = _game, input = _input;
    if (g == null || input == null || g.done) return;
    setState(() {
      _clearNotes();
      input.back();
    });
  });

  void _clearRow() => _guard('clear the row', () {
    final g = _game, input = _input;
    if (g == null || input == null || g.done) return;
    setState(() {
      _clearNotes();
      input.clearTyped();
    });
  });

  void _move(int by) => _guard('move the cursor', () {
    final input = _input;
    if (input == null || (_game?.done ?? true)) return;
    setState(() => input.move(by));
  });

  void _tap(int i) => _guard('tap a tile', () {
    final input = _input;
    if (input == null || (_game?.done ?? true)) return;
    setState(() {
      final fixAt = _fix?.index;
      final fixTapped = fixAt != null && fixAt == i && _invalid != null;
      final again = input.tap(i);
      if (fixTapped && !again) {
        // the arrow asks for another letter there: empty it, say which
        _fixLearned = true;
        input.select(i);
        input.back();
        _fixTried = _fix!.letter;
        _invalid = null;
        _fix = null;
      }
    });
  });

  void _toggleLockAtCursor() => _guard('lock a letter', () {
    final input = _input;
    if (input == null || (_game?.done ?? true)) return;
    setState(() => input.toggleLock(input.cursor));
  });

  /// A double tap on the guesses of board [b] locks its greens.
  void _lockGreens(int b) => _guard('lock the greens', () {
    final g = _game, input = _input;
    if (g == null || input == null || g.done) return;
    final greens = g.greensOf(b);
    if (greens.isEmpty) return;
    setState(() => input.lockAll(greens));
  });

  /// What the counts of a blind game settle at a glance: the colour logic of
  /// the game, at its level (the obvious rules).
  /// A game found adds nothing: its last row is green on its own.
  BlindFacts _facts(LessonGame g) {
    final rows = g.blindRows;
    final found = rows.isNotEmpty && rows.last.green == g.length;
    return BlindLogic.settle(
      found ? rows.sublist(0, rows.length - 1) : rows,
      alphabet: _bank!.letters,
      level: BlindLevel.obvious,
    );
  }

  void _pencil(int r, int i) => _guard('pencil a letter', () {
    final g = _game;
    if (g == null || g.done) return;
    final row = g.boards[0][r];
    final facts = _facts(g);
    setState(() {
      final why = g.pencil.tap(facts, row.word, r, i);
      _message = why == null ? '' : '$why.';
      if (why == null) _teachDots(g, guessed: false);
    });
  });

  void _submit() => _guard('send the guess', () {
    final g = _game, input = _input, bank = _bank;
    if (g == null || input == null || bank == null || g.done) return;
    if (!input.complete) {
      setState(() {
        _message = input.hasBlank
            ? 'a blank cannot be sent. fill it first.'
            : '${g.length == 8 ? 'eight tiles' : 'five letters'} first.';
      });
      return;
    }
    final word = input.word;
    if (g.boards.any((b) => b.any((r) => r.word == word))) {
      setState(() => _message = 'already guessed.');
      return;
    }
    if (!g.isValid(word)) {
      setState(() {
        _refusedBefore = !g.invalid(word);
        _invalid = word;
        _fix = _usesFix ? bank.engine.oneLetterFix(word) : null;
        _fixTried = '';
        _message = '';
      });
      return;
    }
    setState(() {
      _clearNotes();
      g.guess(word);
      _teachDots(g, guessed: true);
      if (g.done) return;
      // the typed letters go, the locks stay (a lockdown's are the game's)
      input.next();
      if (_mode == GameMode.lockdown) {
        input.lockFixed([for (final e in g.greens.entries) (e.key, e.value)]);
      }
    });
  });

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    try {
      if (!_kbSeen) setState(() => _kbSeen = true);
      if (_shift.tapped(e)) {
        _toggleLockAtCursor();
        return KeyEventResult.handled;
      }
      if (e is KeyUpEvent) return KeyEventResult.ignored;
      final hw = HardwareKeyboard.instance;
      if (hw.isControlPressed || hw.isMetaPressed) {
        return KeyEventResult.ignored;
      }
      final k = e.logicalKey;
      if (k == LogicalKeyboardKey.enter) {
        _submit();
      } else if (k == LogicalKeyboardKey.backspace ||
          k == LogicalKeyboardKey.delete) {
        hw.isShiftPressed ? _clearRow() : _back();
      } else if (k == LogicalKeyboardKey.arrowLeft) {
        _move(-1);
      } else if (k == LogicalKeyboardKey.arrowRight) {
        _move(1);
      } else if (e.character != null && e.character!.isNotEmpty) {
        _type(e.character!.toLowerCase());
      } else {
        return KeyEventResult.ignored;
      }
      return KeyEventResult.handled;
    } catch (err) {
      appLog.w('lesson', 'could not read a key: ${err.runtimeType}');
      return KeyEventResult.ignored;
    }
  }

  // --- the coach ---

  static const _pencilLine =
      'the plain tiles are yours: tap one to pencil a colour.';
  static const _dotWhy =
      'a dot is worked out for you, for convenience. only basic sums are '
      'done, so not every tile gets one.';

  /// a, b and c.
  static String _list(Iterable<Object> xs) {
    final l = [for (final x in xs) '$x'];
    if (l.length <= 1) return l.join();
    return '${l.sublist(0, l.length - 1).join(', ')} and ${l.last}';
  }

  /// What a tile of the colour [m] is, in words.
  static String _colour(Mark m) => switch (m) {
    Mark.correct => 'in the right place',
    Mark.present => 'in the wrong place',
    Mark.absent => 'grey',
  };

  /// The dot of a colour, as the line names it: what the colour means.
  static String _dotKind(Mark m) => switch (m) {
    Mark.correct => 'right-place',
    Mark.present => 'wrong-place',
    Mark.absent => 'grey',
  };

  /// The colour of a settled dot, as the line names it.
  String get _dotWord =>
      Theme.of(context).brightness == Brightness.dark ? 'white' : 'black';

  /// A blind lesson: picks the line about the dots from what the board shows,
  /// after a guess ([guessed]) or a pencilled colour. A tile newly settled
  /// comes first, then a dot on a plain tile of a colour not yet explained;
  /// after a guess with neither, the pencil line.
  void _teachDots(LessonGame g, {required bool guessed}) {
    if (_mode != GameMode.blind || g.done) return;
    try {
      final facts = _facts(g);
      final rows = g.boards[0];
      final fresh = <(int, int)>[
        for (var r = 0; r < rows.length; r++)
          for (var i = 0; i < g.length; i++)
            if (facts.tile(r, i) != null && !_taughtTiles.contains((r, i)))
              (r, i),
      ];
      if (fresh.isNotEmpty) {
        _settledLine(g, facts, fresh);
        _taughtTiles.addAll(fresh);
        return;
      }
      for (var r = 0; r < rows.length; r++) {
        for (var i = 0; i < g.length; i++) {
          final m = g.pencil.seen(facts, rows[r].word, r, i);
          if (m == null || _taughtSeen.contains(m)) continue;
          _seenLine(g, facts, r, i, m);
          _taughtSeen.add(m);
          return;
        }
      }
      if (guessed) {
        _dotLine = _pencilLine;
        _dotExample = null;
      }
    } catch (e) {
      appLog.w('lesson', 'could not explain the dots: ${e.runtimeType}');
    }
  }

  /// The tile [t] settled, in words: its letter, its guess, its colour and
  /// the rule that settled it.
  String _settledWhy(LessonGame g, BlindFacts facts, (int, int) t) {
    final (r, i) = t;
    final why = facts
        .why(r, i)
        ?.replaceFirst(RegExp(r'^(grey|right place|wrong place): '), '');
    return 'the ${g.boards[0][r].word[i]} of guess ${r + 1} is '
        '${_colour(facts.tile(r, i)!)}${why == null ? '.' : ': $why'}';
  }

  /// The line for the tiles [fresh] the counts have just settled.
  void _settledLine(LessonGame g, BlindFacts facts, List<(int, int)> fresh) {
    final rows = g.boards[0];
    String letters(Iterable<(int, int)> ts) =>
        _list({for (final (r, i) in ts) rows[r].word[i]});
    if (_taughtTiles.isEmpty) {
      // the first dot of the lesson: what a dot is, and this one
      final r = fresh.first.$1;
      final row = rows[r];
      final zero =
          row.green + row.yellow == 0 &&
          fresh.length == g.length &&
          fresh.every((t) => t.$1 == r);
      final n = {for (final (_, i) in fresh) row.word[i]}.length;
      final why = zero
          ? '0 right, 0 elsewhere, so ${letters(fresh)} '
                '${n == 1 ? 'is' : 'are'} out.'
          : _settledWhy(g, facts, fresh.first);
      final (lr, li) = fresh.last;
      _dotLine = '$_dotWhy a {dot} dot: settled by the counts. $why';
      _dotExample = (
        ch: rows[lr].word[li],
        mark: facts.tile(lr, li),
        helper: true,
        seen: null,
      );
      return;
    }
    // a letter already grey in an earlier guess: the guess it is out by
    int? outBy((int, int) t) {
      final (r, i) = t;
      if (facts.tile(r, i) != Mark.absent) return null;
      for (final (r2, j)
          in _taughtTiles.toList()..sort((a, b) => a.$1 - b.$1)) {
        if (r2 < r &&
            rows[r2].word[j] == rows[r].word[i] &&
            facts.tile(r2, j) == Mark.absent) {
          return r2;
        }
      }
      return null;
    }

    _dotExample = null;
    final other = fresh.where((t) => outBy(t) == null).toList();
    if (other.isNotEmpty) {
      _dotLine = '${_settledWhy(g, facts, other.first)} the {dot} dot says so.';
      return;
    }
    final from = {for (final t in fresh) outBy(t)! + 1}.toList()..sort();
    final n = {for (final (r, i) in fresh) rows[r].word[i]}.length;
    _dotLine =
        '${letters(fresh)} ${n == 1 ? 'is' : 'are'} out by '
        '${from.length == 1 ? 'guess' : 'guesses'} ${_list(from)}, so '
        '${n == 1 ? 'it is' : 'they are'} grey here too, with the {dot} dot. '
        '$_pencilLine';
  }

  /// The line for the dot [m] on the plain tile [i] of row [r]: its letter is
  /// marked that colour elsewhere on the board.
  void _seenLine(LessonGame g, BlindFacts facts, int r, int i, Mark m) {
    final rows = g.boards[0];
    final ch = rows[r].word[i];
    final col = _colour(m), dot = _dotKind(m);
    (int, int)? src;
    for (var r2 = 0; r2 < rows.length && src == null; r2++) {
      for (var j = 0; j < g.length; j++) {
        if ((r2, j) == (r, i) || rows[r2].word[j] != ch) continue;
        if (g.pencil.shown(facts, rows[r2].word, r2, j) == m) {
          src = (r2, j);
          break;
        }
      }
    }
    final mine = src != null && facts.tile(src.$1, src.$2) == null;
    final guess = src == null ? '' : 'guess ${src.$1 + 1}';
    if (_taughtSeen.isEmpty) {
      _dotLine = src == null
          ? 'a $dot dot on a plain tile: that letter is $col on the keys.'
          : mine
          ? 'a $dot dot on a plain tile: you marked that letter $col '
                'elsewhere on this board. $ch is $col in $guess.'
          : 'a $dot dot on a plain tile: that letter is $col elsewhere on '
                'this board. $ch is $col in $guess.';
    } else {
      _dotLine = src == null
          ? 'a $dot dot: $ch is $col on the keys.'
          : 'a $dot dot: $ch is ${mine ? 'marked ' : ''}$col elsewhere on '
                'this board, in $guess.';
      if (_taughtSeen.length == 2) {
        _dotLine =
            '$_dotLine grey, wrong place or right place: as marked there.';
      }
    }
    _dotExample = (ch: ch, mark: null, helper: false, seen: m);
  }

  /// The blind lesson's line about the dots, with the colour of a settled dot
  /// named for the theme.
  String get _dotShown =>
      (_dotLine ?? _pencilLine).replaceAll('{dot}', _dotWord);

  /// The one quiet line under the board.
  String get _line {
    final g = _game!;
    if (_message.isNotEmpty) return _message;
    if (_invalid != null) {
      return switch (_mode) {
        GameMode.equations => g.whyNot(_invalid!) ?? 'not a true equation.',
        GameMode.lockdown =>
          _refusedBefore ? 'not in the word list.' : lockdownBadWord,
        GameMode.themed => 'not a place name.',
        _ =>
          'not a word.'
              '${_fix != null && !_fixLearned ? ' tap the arrow to change a letter.' : ''}',
      };
    }
    if (_fixTried.isNotEmpty) return 'try ${_fixTried.toLowerCase()} there.';
    final n = g.made;
    if (g.done) {
      return switch (_mode) {
        GameMode.mastermind => 'cornered.',
        GameMode.quartet => 'all four solved.',
        GameMode.relay => 'all four words solved.',
        _ => 'solved.',
      };
    }
    return switch (_mode) {
      GameMode.quartet =>
        n == 0
            ? 'four boards. one guess goes to all four.'
            : n < 2
            ? 'each board answers on its own.'
            : 'solve a board and it is done.',
      GameMode.relay =>
        g.active == 0 && n == 0
            ? 'four words, one after another. solve this one to open the next.'
            : g.active == 0
            ? 'letters you lock carry to the next word.'
            : 'next word. your locks stay, and old guesses can solve it.',
      GameMode.lockdown =>
        n == 0
            ? 'right places lock by themselves. a bad word costs a heart.'
            : 'the letters in place are locked. fill in the rest.',
      GameMode.blind =>
        n == 0
            ? 'no colours. you see counts: right place, wrong place.'
            : _dotShown,
      GameMode.equations =>
        n == 0
            ? 'find the equation. eight tiles, one = sign. it must be true.'
            : 'each tile answers: right place, wrong place or not in it.',
      GameMode.mastermind =>
        n == 0
            ? 'the word dodges you. it settles only when cornered.'
            : 'the number shows the words still possible.',
      GameMode.themed => 'place names only. in english.',
      _ => '',
    };
  }

  /// The small line over the coach: what is solved, which word, how many words
  /// are still possible.
  String? get _status {
    final g = _game!;
    return switch (_mode) {
      GameMode.quartet => '${g.solved.where((s) => s).length} of 4 solved',
      GameMode.relay => 'word ${g.done ? 4 : g.active + 1} of 4',
      GameMode.mastermind => '${g.candidates.length} possible words',
      _ => null,
    };
  }

  // --- view ---

  @override
  Widget build(BuildContext context) {
    if (_mode == GameMode.classic) {
      // classic has no screen of its own: its lesson is the first game again
      return FirstGamePage(
        practice: true,
        onDone: () => _end(taught: true),
        onClose: () => _end(taught: false),
      );
    }
    final lang = _bank?.language;
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: Scaffold(
        appBar: AppBar(
          centerTitle: true,
          automaticallyImplyLeading: false,
          title: lang == null
              ? const Text('lesson', key: ValueKey('game-title'))
              : gameTitle(context, language: lang, mode: _mode, text: 'lesson'),
          actions: [
            IconButton(
              key: const ValueKey('lesson-close'),
              tooltip: 'close',
              onPressed: () => _guard('close', () => _end(taught: false)),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: _game == null
                  ? Center(
                      child: _failed
                          ? const Caption('the words could not be loaded.')
                          : null,
                    )
                  : _lesson(Theme.of(context).colorScheme),
            ),
          ),
        ),
      ),
    );
  }

  Widget _lesson(ColorScheme c) {
    final g = _game!;
    return Column(
      children: [
        Expanded(child: _board(g)),
        _statusRow(g),
        _coach(c, g),
        if (!g.done) _keyboard(g),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _board(LessonGame g) {
    final input = _input!;
    if (_mode.multi) {
      return LessonMultiBoard(
        game: g,
        input: input,
        onSelect: _tap,
        onClear: _clearRow,
        onLockGreens: _lockGreens,
      );
    }
    final blind = _mode == GameMode.blind;
    return LessonBoard(
      game: g,
      input: input,
      onSelect: _tap,
      onClear: _clearRow,
      onLockGreens: () => _lockGreens(0),
      onPencil: blind ? _pencil : null,
      fixAt: _invalid != null ? _fix?.index : null,
      facts: blind ? _facts(g) : null,
    );
  }

  Widget _statusRow(LessonGame g) {
    if (_mode == GameMode.lockdown) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: HeartsRow(total: g.heartsTotal, left: g.hearts),
      );
    }
    final s = _status;
    if (s == null) return const SizedBox(height: 24);
    return SizedBox(
      height: 24,
      child: Center(child: Caption(s, key: const ValueKey('lesson-status'))),
    );
  }

  Widget _coach(ColorScheme c, LessonGame g) {
    final line = g.done || _line != _dismissed ? _line : '';
    final bad = _invalid != null || _message.isNotEmpty;
    final gotIt = g.done || (g.made >= 2 && line.isNotEmpty);
    final ex = _dotExample;
    final example =
        _mode == GameMode.blind &&
        !g.done &&
        ex != null &&
        line.isNotEmpty &&
        !bad &&
        line == _dotShown;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (line.isNotEmpty)
              Text(
                line,
                key: const ValueKey('coach'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: bad
                      ? c.error
                      : c.onSurface.withValues(alpha: dimAlpha),
                ),
              ),
            if (example)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: MarkTile(
                  ex.ch,
                  key: const ValueKey('coach-example'),
                  mark: ex.mark,
                  size: 28,
                  helper: ex.helper,
                  seen: ex.seen,
                ),
              ),
            if (gotIt)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: g.done
                    ? FilledButton(
                        key: const ValueKey('lesson-got-it'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(160, 44),
                        ),
                        onPressed: () =>
                            _guard('finish', () => _end(taught: true)),
                        child: const Text('got it'),
                      )
                    : TextButton(
                        key: const ValueKey('lesson-got-it'),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(44, 44),
                        ),
                        onPressed: () => _guard('hide the tip', () {
                          appState.markTaught(_mode);
                          setState(() => _dismissed = line);
                        }),
                        child: const Text('got it'),
                      ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _keyboard(LessonGame g) {
    final bank = _bank!;
    final Map<String, Mark> marks;
    switch (_mode) {
      case GameMode.relay:
        marks = g.keyMarks(g.active);
      case GameMode.blind:
        marks = g.pencil.keyboard(_facts(g));
      case GameMode.equations:
        marks = g.keyMarks(0);
      default:
        marks = _mode.multi ? const {} : g.keyMarks(0);
    }
    return LetterKeyboard(
      letters: bank.letters,
      numberPad: _mode.isEquations,
      onCursor: _move,
      marks: marks,
      quadMarks: _mode == GameMode.quartet ? g.quadMarks() : const {},
      onLetter: _type,
      onBlank: () => _type(GuessInput.blank),
      onEnter: _submit,
      onBack: _back,
    );
  }
}
