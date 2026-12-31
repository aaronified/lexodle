import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_log.dart';
import 'confetti.dart';
import 'celebration.dart';
import 'learn_log.dart';
import 'flip_reveal.dart';
import 'sounds.dart';
import 'calc_dialog.dart';
import 'key_why.dart';
import 'keyboard.dart';
import 'l10n/tr.dart';
import 'logic.dart';
import 'main.dart';
import 'master_game.dart';
import 'modes.dart';
import 'swipe_clear.dart';
import 'ui.dart';
import 'ui_kit.dart' show LearnTitle;
import 'words.dart';

/// How to master, a screen of learn: a real game (classic or blind)
/// with the numbers behind every step one tap away: the words that fit, the
/// likeliest answers, the best guesses for skill and the best bets for luck, and
/// the logic of every colour. The screen itself stays quiet: a board, a
/// keyboard, four small buttons and the words that fit.
class MasterPage extends StatefulWidget {
  const MasterPage({
    super.key,
    required this.bank,
    required this.kind,
    @visibleForTesting this.game,
  });
  final WordBank bank;
  final MasterKind kind;

  /// A game made by the caller (a test, which does not want the analysis).
  final MasterGame? game;

  @override
  State<MasterPage> createState() => _MasterPageState();
}

class _MasterPageState extends State<MasterPage> {
  // the row being typed, kept in view as the guesses grow
  final _typingKey = GlobalKey();

  late final MasterGame game =
      widget.game ??
      MasterGame(
        bank: widget.bank,
        kind: widget.kind,
        length: appState.learnLength,
        draw: appState.learnDraw,
      );

  @override
  void dispose() {
    if (widget.game == null) game.dispose();
    super.dispose();
  }

  // ---- helpers ----

  String get _head => widget.kind == MasterKind.classic
      ? tr.learnMasterHead
      : tr.learnMasterHeadMode(GameMode.values.byName(widget.kind.name).label);

  /// The reason of the colour on tile [i] of blind guess [r], in a dialog.
  void _why(int r, int i) {
    if (!mounted) return;
    try {
      final ch = game.rows[r].word[i];
      showHairlineDialog<void>(
        context,
        title: '$ch · ${tr.helpWhyTile(r + 1, i + 1)}',
        children: [
          Text(
            _blindWhy(r, i),
            key: const ValueKey('tile-why'),
            style: const TextStyle(fontSize: 13, height: 1.5),
          ),
        ],
      );
    } catch (e) {
      appLog.w('learn', 'could not explain a tile: ${e.runtimeType}');
    }
  }

  /// Why key [ch] is coloured as it is, in a dialog (a long press).
  void _keyWhy(String ch) {
    if (!mounted) return;
    explainKey(context, ch, () => _keyText(ch));
  }

  String _keyText(String ch) {
    try {
      final pool = game.pool;
      final p = pool.length;
      if (game.deduced[ch] == Mark.absent) {
        return tr.learnKeyRuledOut(ch, _n(p));
      }
      final places = <int>{};
      var guessed = false;
      for (final r in game.rows) {
        for (var i = 0; i < r.word.length; i++) {
          if (r.word[i] == ch) {
            guessed = true;
            places.add(i);
          }
        }
      }
      if (!guessed) {
        final k = _count(pool, (x) => x.contains(ch));
        return tr.learnKeyNotGuessed(_n(k), _n(p), ch);
      }
      final green = _count(pool, (x) => places.any((i) => x[i] == ch));
      final yellow = _count(
        pool,
        (x) => [
          for (var i = 0; i < x.length; i++)
            if (x[i] == ch && !places.contains(i)) i,
        ].isNotEmpty,
      );
      final none = _count(pool, (x) => !x.contains(ch));
      final (g, y) = game.keyChances[ch] ?? (0.0, 0.0);
      final where = [for (final i in places.toList()..sort()) '${i + 1}'];
      return tr.learnKeyGuessed(
        _n(p),
        _n(green),
        ch,
        _and(where),
        _n(yellow),
        _n(none),
        _pc(g),
        _pc(y),
      );
    } catch (e) {
      appLog.w('learn', 'could not explain a key: ${e.runtimeType}');
      return tr.learnNoExplanation;
    }
  }

  void _toast(String text) {
    if (!mounted) return;
    try {
      showToast(context, text);
    } catch (e) {
      appLog.w('learn', 'could not show a toast: ${e.runtimeType}');
    }
  }

  Future<void> _submit() async {
    try {
      final over = game.done;
      final why = await game.submit();
      if (why != null) {
        Sounds.reject();
        _toast(why);
      }
      if (why == null) {
        if (!over && game.done && mounted) {
          Sounds.won();
          Confetti.rain(context);
          _record();
        }
        _showTyping();
      }
    } catch (e) {
      appLog.w('learn', 'could not play a guess: ${e.runtimeType}');
    }
  }

  /// Puts the word solved in the learn log: how good every guess was, and
  /// whether the words or the best guesses were looked at. A word whose guesses
  /// could not all be scored is left out.
  void _record() {
    try {
      final guesses = game.played;
      if (guesses.isEmpty || guesses.any((g) => !g.ready)) return;
      final earned = appState.recordLearn(
        LearnEvent(
          kind: LearnKind.free,
          language: widget.bank.language.code,
          length: game.length,
          date: DateTime.now().toIso8601String().substring(0, 10),
          questions: guesses.length,
          right: guesses.where((g) => g.skill >= 99.99).length,
          avgSkill: guesses.fold(0.0, (s, g) => s + g.skill) / guesses.length,
          hints: game.peeks,
          mode: widget.kind == MasterKind.blind
              ? GameMode.blind
              : GameMode.classic,
        ),
      );
      if (earned.isNotEmpty && mounted) {
        showMedalToast(context, earned, lexPaid(earned, appState.lex.lastPaid));
      }
    } catch (e) {
      appLog.w('learn', 'could not record a word: ${e.runtimeType}');
    }
  }

  /// After a guess, scroll the list so the row being typed is in view.
  void _showTyping() {
    try {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          final box = _typingKey.currentContext;
          if (!mounted || box == null) return;
          Scrollable.ensureVisible(
            box,
            duration: const Duration(milliseconds: 200),
          );
        } catch (e) {
          appLog.w('learn', 'could not scroll to the row: ${e.runtimeType}');
        }
      });
    } catch (e) {
      appLog.w('learn', 'could not scroll to the row: ${e.runtimeType}');
    }
  }

  /// A swipe left along a blind row clears the colours pencilled on it.
  Widget _swipeRow(int r, Widget row) => game.blind
      ? SwipeClear(
          onClear: () {
            try {
              game.clearRow(r);
            } catch (e) {
              appLog.w('learn', 'could not clear a row: ${e.runtimeType}');
            }
          },
          child: row,
        )
      : row;

  void _tap(int row, int i) {
    try {
      final why = game.tapTile(row, i);
      if (why != null) _toast(why);
    } catch (e) {
      appLog.w('learn', 'could not mark a tile: ${e.runtimeType}');
    }
  }

  void _type(String ch) {
    try {
      game.type(ch);
    } catch (e) {
      appLog.w('learn', 'could not type a letter: ${e.runtimeType}');
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent)
      return KeyEventResult.ignored;
    if (HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isAltPressed) {
      return KeyEventResult.ignored;
    }
    if (e.logicalKey == LogicalKeyboardKey.backspace) {
      game.back();
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.enter ||
        e.logicalKey == LogicalKeyboardKey.numpadEnter) {
      _submit();
      return KeyEventResult.handled;
    }
    final ch = e.character;
    if (ch != null &&
        ch.runes.length == 1 &&
        RegExp(r'^\p{L}$', unicode: true).hasMatch(ch)) {
      _type(ch.toLowerCase());
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // ---- build ----

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Scaffold(
        appBar: AppBar(
          title: LearnTitle(_head, flag: widget.bank.language.flag),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: ListenableBuilder(
                listenable: game,
                builder: (context, _) => Column(
                  children: [
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(
                          pageMargin,
                          pageTopGap,
                          pageMargin,
                          12,
                        ),
                        children: [
                          _hint(c),
                          const SizedBox(height: 10),
                          _board(),
                          const SizedBox(height: 10),
                          if (game.done) _over(c),
                          const SizedBox(height: 10),
                          _buttons(),
                          const SizedBox(height: 14),
                          _poolBlock(c),
                        ],
                      ),
                    ),
                    // the keyboard stays put under the scroll, not with the guesses
                    if (!game.done)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          pageMargin,
                          0,
                          pageMargin,
                          12,
                        ),
                        child: _keyboard(),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _hint(ColorScheme c) {
    final text = switch (widget.kind) {
      MasterKind.classic => tr.learnMasterHintClassic,
      MasterKind.blind => tr.learnMasterHintBlind,
    };
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 6,
      children: [
        Text(
          text,
          style: TextStyle(
            fontSize: 13,
            color: c.onSurface.withValues(alpha: dimAlpha),
          ),
        ),
        _Pill(
          tr.learnNewWord,
          key: const ValueKey('master-new'),
          onTap: () {
            try {
              game.restart();
            } catch (e) {
              appLog.w('learn', 'could not restart: ${e.runtimeType}');
            }
          },
        ),
      ],
    );
  }

  Widget _board() {
    const gap = 6.0;
    final blind = game.blind;
    final length = game.length;
    return LayoutBuilder(
      builder: (context, box) {
        final slots = length + (blind ? 2 : 0);
        final extra = blind ? gap * 2 + 4 : 0.0;
        final size = max(
          20.0,
          min(44.0, (box.maxWidth - gap * (length - 1) - extra) / slots),
        );
        Widget row(
          List<Widget> tiles, {
          List<Widget> counts = const [],
          Key? key,
        }) => Padding(
          key: key,
          padding: const EdgeInsets.only(bottom: 5),
          child: Row(
            children: [
              for (var i = 0; i < tiles.length; i++) ...[
                if (i > 0) const SizedBox(width: gap),
                tiles[i],
              ],
              if (counts.isNotEmpty) ...[
                const SizedBox(width: gap * 2),
                for (var i = 0; i < counts.length; i++) ...[
                  if (i > 0) const SizedBox(width: 4),
                  counts[i],
                ],
              ],
            ],
          ),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var r = 0; r < game.rows.length; r++)
              _swipeRow(
                r,
                row(
                  [
                    for (var i = 0; i < length; i++)
                      blind
                          ? _BlindTile(
                              game.rows[r].word[i],
                              key: ValueKey('blind-$r-$i'),
                              seed: tileSeed(r, i),
                              mark: game.shownAt(r, i),
                              // every colour has its reason behind a dot: on
                              // a tile the counts set, it is the helper's dot
                              helper: false,
                              fixed: game.helperAt(r, i),
                              wrong: game.wrongAt(r, i),
                              seen: game.seenAt(r, i),
                              size: size,
                              onTap: () => _tap(r, i),
                              infoKey: ValueKey('info-$r-$i'),
                              onInfo: game.shownAt(r, i) == null
                                  ? null
                                  : () => _why(r, i),
                            )
                          : MarkTile(
                              game.rows[r].word[i],
                              mark: game.rows[r].marks[i],
                              seed: tileSeed(r, i),
                              size: size,
                            ),
                  ],
                  counts: blind
                      ? [
                          MarkTile(
                            '${game.rows[r].green}',
                            key: ValueKey('count-green-$r'),
                            seed: tileSeed(r, 'green'),
                            mark: Mark.correct,
                            size: size,
                          ),
                          MarkTile(
                            '${game.rows[r].yellow}',
                            key: ValueKey('count-yellow-$r'),
                            seed: tileSeed(r, 'yellow'),
                            mark: Mark.present,
                            size: size,
                          ),
                        ]
                      : const [],
                ),
              ),
            if (!game.done)
              row(
                key: _typingKey,
                [
                  for (var i = 0; i < length; i++)
                    MarkTile(
                      i < game.typed.length ? game.typed[i] : '',
                      cursor: i == game.typed.length,
                      seed: tileSeed(game.rows.length, i),
                      size: size,
                    ),
                ],
                counts: blind
                    ? [
                        for (final kind in ['green', 'yellow'])
                          MarkTile(
                            '',
                            mark: Mark.absent,
                            seed: tileSeed(game.rows.length, kind),
                            size: size,
                          ),
                      ]
                    : const [],
              ),
          ],
        );
      },
    );
  }

  Widget _keyboard() {
    final blind = game.blind;
    return LetterKeyboard(
      letters: widget.bank.letters(game.length),
      onLetter: _type,
      onEnter: _submit,
      onBack: game.back,
      marks: blind
          ? {
              for (final e in game.deduced.entries)
                if (e.value == Mark.absent) e.key: Mark.absent,
            }
          : game.keyMarks,
      chances: blind ? game.keyChances : const {},
      onInfo: blind ? _keyWhy : null,
    );
  }

  Widget _over(ColorScheme c) {
    final word = game.answer ?? (game.rows.isEmpty ? '' : game.rows.last.word);
    final n = game.rows.length;
    return Text(
      tr.learnWordWas(word, n),
      key: const ValueKey('master-over'),
      style: TextStyle(fontSize: 14, color: c.primary),
    );
  }

  Widget _buttons() => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      _Pill(
        tr.learnLikeliest,
        key: const ValueKey('master-likeliest'),
        onTap: _likeliest,
      ),
      _Pill(
        tr.learnBestForSkill,
        key: const ValueKey('master-skill'),
        onTap: () => _best(skill: true),
      ),
      _Pill(
        tr.learnBestForLuck,
        key: const ValueKey('master-luck'),
        onTap: () => _best(skill: false),
      ),
      _Pill(tr.learnLogic, key: const ValueKey('master-logic'), onTap: _logic),
    ],
  );

  // ---- the words that fit ----

  Widget _poolBlock(ColorScheme c) {
    final n = game.pool.length;
    final list = game.pool.take(24).join(' ') + (n > 24 ? ' …' : '');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            // a long count in some languages wraps beside the dot
            Flexible(child: Caption(tr.learnWordFits(n, _n(n)))),
            const SizedBox(width: 8),
            CalcDot(_poolSpec()),
          ],
        ),
        const SizedBox(height: 8),
        InkWell(
          key: const ValueKey('master-pool'),
          onTap: _allWords,
          child: Text(
            list,
            style: TextStyle(
              fontSize: 13,
              height: 1.7,
              color: c.onSurface.withValues(alpha: dimAlpha),
            ),
          ),
        ),
      ],
    );
  }

  CalcSpec _poolSpec() {
    final n0 = game.words.length;
    final n = game.pool.length;
    final rows = <(String, String)>[(tr.learnPoolAll, _n(n0))];
    for (final r in game.rows) {
      rows.add(('${r.word}  ${_label(r)}', '${_n(r.before)} → ${_n(r.after)}'));
    }
    final bits = n > 0 && n0 > 0 ? log(n0 / n) / ln2 : 0.0;
    return CalcSpec(
      metric: 'bits',
      title: tr.learnPoolTitle,
      intro: game.blind ? tr.learnPoolIntroBlind : tr.learnPoolIntro,
      rows: rows,
      result: (tr.learnPoolResult, _n(n)),
      note: tr.learnPoolNote(_n(n0), _n(n), bits.toStringAsFixed(2)),
    );
  }

  void _allWords() => _dialog(() {
    game.peeks++;
    final n = game.pool.length;
    return showHairlineDialog<void>(
      context,
      title: tr.learnPoolWordsTitle(n, _n(n)),
      titleColor: bitsColor(Theme.of(context).colorScheme),
      children: [
        Text(
          tr.learnPoolOrder,
          style: const TextStyle(fontSize: 13, height: 1.5),
        ),
        const SizedBox(height: 8),
        Text(
          game.pool.join(' '),
          key: const ValueKey('master-all-words'),
          style: const TextStyle(fontSize: captionSize, height: 1.8),
        ),
      ],
    );
  });

  // ---- dialogs ----

  void _dialog(Future<void> Function() open) {
    try {
      open();
    } catch (e) {
      appLog.w('learn', 'could not open a dialog: ${e.runtimeType}');
    }
  }

  void _likeliest() => _dialog(() {
    game.peeks++;
    final c = Theme.of(context).colorScheme;
    final n = game.pool.length;
    return showHairlineDialog<void>(
      context,
      title: tr.learnLikeliestTitle,
      titleColor: luckColor(c),
      children: [
        Text(
          tr.learnLikeliestDrawn(_n(n)),
          style: const TextStyle(fontSize: 13, height: 1.5),
        ),
        const SizedBox(height: 8),
        for (final w in game.likeliest)
          _optionRow(
            word: w,
            line: Text(tr.learnChance(_pc(_chanceOf(w))), style: _dimStyle(c)),
          ),
      ],
    );
  });

  void _best({required bool skill}) => _dialog(() {
    game.peeks++;
    final c = Theme.of(context).colorScheme;
    if (!skill) unawaited(game.findBets());
    return showHairlineDialog<void>(
      context,
      title: skill ? tr.learnSkillTitle : tr.learnLuckTitle,
      titleColor: skill ? skillColor(c) : luckColor(c),
      children: [
        ListenableBuilder(
          listenable: game,
          builder: (context, _) => _bestBody(skill),
        ),
      ],
    );
  });

  Widget _bestBody(bool skill) {
    final c = Theme.of(context).colorScheme;
    final last = game.last;
    final land = game.landscape;
    final n = game.pool.length;
    final lines = <Widget>[
      Text.rich(
        TextSpan(
          children: measureSpans(
            c,
            skill ? tr.learnSkillExplain : tr.learnLuckBetExplain,
          ),
        ),
        style: const TextStyle(fontSize: 13, height: 1.5),
      ),
      const SizedBox(height: 8),
    ];
    if (last != null) {
      lines.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  tr.learnLastGuess(last.guess),
                  style: const TextStyle(fontSize: captionSize),
                ),
              ),
              Text(
                skill
                    ? tr.learnSkillValue('${last.skill.round()}')
                    : tr.learnLuckValue(luckText(last.luck)),
                style: TextStyle(
                  fontSize: captionSize,
                  fontWeight: FontWeight.bold,
                  color: skill ? skillColor(c) : luckColor(c),
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (land == null || (!skill && game.betsForLuck == null)) {
      lines.add(
        Text(
          game.analysing || game.analyse
              ? tr.learnBestWorking
              : tr.learnBestNotWorked,
          style: _dimStyle(c),
        ),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: lines,
      );
    }
    final bits = n > 0 ? log(n) / ln2 : 0.0;
    if (skill) {
      for (final r in game.bestForSkill) {
        final plot = game.plotOf(r.word, best: land.bestGain);
        final groups = plot.outcomes.length;
        final h = plot.expected;
        lines.add(
          _optionRow(
            word: r.word,
            line: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: tr.learnBitsValue(h.toStringAsFixed(2)),
                    style: TextStyle(
                      color: skillColor(c),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  TextSpan(text: tr.learnGroupsSkill(groups, r.skill.round())),
                ],
              ),
              style: _dimStyle(c),
            ),
            dot: CalcSpec(
              metric: 'skill',
              title: r.word,
              intro: tr.learnSkillIntro(r.word, _n(n)),
              rows: [
                (tr.learnGroupsMade, '$groups'),
                (tr.learnBitsGainedH, h.toStringAsFixed(2)),
                (tr.learnBestBits, land.bestGain.toStringAsFixed(2)),
                (tr.learnBitsToFind, 'log₂ $n = ${bits.toStringAsFixed(2)}'),
              ],
              result: (tr.learnSkillFormula, '${r.skill.round()}'),
              note: game.blind ? tr.learnSkillNoteBlind : tr.learnSkillNote,
              plot: plot,
            ),
          ),
        );
      }
    } else {
      for (final word in game.betsForLuck ?? const <String>[]) {
        final plot = game.plotOf(word, best: land.bestGain);
        var up = 0.0, down = 0.0;
        for (final o in plot.outcomes) {
          if (o.gain > plot.expected + riskTolerance) up += o.chance;
          if (o.gain < plot.expected - riskTolerance) down += o.chance;
        }
        lines.add(
          _optionRow(
            word: word,
            line: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: tr.learnLucky(_pc(up)),
                    style: TextStyle(
                      color: luckColor(c),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  TextSpan(
                    text: tr.learnBitsOnAverage(
                      plot.expected.toStringAsFixed(2),
                    ),
                  ),
                ],
              ),
              style: _dimStyle(c),
            ),
            dot: CalcSpec(
              metric: 'luck',
              title: word,
              intro: tr.learnLuckIntro(word, _pc(up)),
              rows: [
                (
                  tr.learnAverageGain,
                  tr.learnBitsValue(plot.expected.toStringAsFixed(2)),
                ),
                (tr.learnChanceMore, _pc(up)),
                (tr.learnChanceLess, _pc(down)),
                (tr.learnGroupsMade, '${plot.outcomes.length}'),
              ],
              result: (tr.learnLuckIsReply, tr.learnNotTheGuess),
              note: tr.learnLuckNote,
              plot: plot,
            ),
          ),
        );
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: lines,
    );
  }

  /// One candidate: its word, a line about it, an info dot when it has a
  /// calculation, and "use".
  Widget _optionRow({
    required String word,
    required Widget line,
    CalcSpec? dot,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Text(
            word,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          const SizedBox(width: 10),
          Expanded(child: line),
          if (dot != null) ...[CalcDot(dot), const SizedBox(width: 8)],
          _Pill(
            tr.learnUse,
            key: ValueKey('use-$word'),
            onTap: () {
              try {
                game.use(word);
                Navigator.pop(context);
              } catch (e) {
                appLog.w('learn', 'could not use a word: ${e.runtimeType}');
              }
            },
          ),
        ],
      ),
    );
  }

  TextStyle _dimStyle(ColorScheme c) => TextStyle(
    fontSize: captionSize,
    height: 1.4,
    color: c.onSurface.withValues(alpha: dimAlpha),
  );

  /// The chance of [word] being the answer, among the words that fit.
  double _chanceOf(String word) {
    final w = game.weights;
    if (w == null) return game.pool.isEmpty ? 0 : 1 / game.pool.length;
    var total = 0.0;
    for (final x in game.pool) {
      total += max(w[x] ?? 1, 1);
    }
    return total <= 0 ? 0 : max(w[word] ?? 1, 1) / total;
  }

  // ---- the logic of the colours ----

  void _logic() => _dialog(() {
    final c = Theme.of(context).colorScheme;
    return showHairlineDialog<void>(
      context,
      title: tr.learnLogicTitle,
      titleColor: bitsColor(c),
      children: [_logicBody(c)],
    );
  });

  Widget _logicBody(ColorScheme c) {
    if (game.rows.isEmpty) {
      return Text(
        tr.learnLogicEmpty,
        style: const TextStyle(fontSize: 13, height: 1.5),
      );
    }
    final intro = game.blind ? tr.learnLogicBlind : tr.learnLogicColours;
    final dim = _dimStyle(c);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(intro, style: const TextStyle(fontSize: 13, height: 1.5)),
        const SizedBox(height: 6),
        for (var r = 0; r < game.rows.length; r++)
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              key: ValueKey('logic-$r'),
              initiallyExpanded: r == game.rows.length - 1,
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 8),
              shape: const Border(),
              collapsedShape: const Border(),
              title: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: game.rows[r].word,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    TextSpan(
                      text:
                          '  ${_label(game.rows[r])}  ·  '
                          '${_n(game.rows[r].before)} → '
                          '${_n(game.rows[r].after)}',
                      style: dim,
                    ),
                  ],
                ),
                style: const TextStyle(fontSize: 14),
              ),
              children: [
                for (var i = 0; i < game.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _BlindTile(
                          game.rows[r].word[i],
                          seed: tileSeed(r, i),
                          mark: game.blind
                              ? game.shownAt(r, i)
                              : game.rows[r].marks[i],
                          helper: false,
                          size: 26,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${i + 1}. ${_tileLogic(r, i)}',
                            style: const TextStyle(
                              fontSize: captionSize,
                              height: 1.45,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  int _count(List<String> pool, bool Function(String) f) =>
      pool.where(f).length;

  /// Why tile [i] of guess [r] has its colour.
  String _tileLogic(int r, int i) {
    final row = game.rows[r];
    final ch = row.word[i];
    final pool = game.pools[r];
    final p = _n(pool.length);
    final others = [
      for (var j = 0; j < row.word.length; j++)
        if (row.word[j] == ch && j != i) j,
    ];
    final more = others.isEmpty
        ? ''
        : tr.learnAlsoAt(ch, others.map((j) => j + 1).join(', '));
    if (!game.blind) {
      switch (row.marks[i]) {
        case Mark.correct:
          final k = _count(pool, (x) => x[i] == ch);
          return tr.learnLogicCorrect(ch, i + 1, p, _n(k));
        case Mark.present:
          final k = _count(pool, (x) => x.contains(ch) && x[i] != ch);
          return tr.learnLogicPresent(ch, i + 1, _n(k), p, more);
        case Mark.absent:
          final sibling = others.any((j) => row.marks[j] != Mark.absent);
          if (sibling) return tr.learnLogicNoMore(ch, more);
          final k = _count(pool, (x) => !x.contains(ch));
          return tr.learnLogicAbsent(ch, _n(k), p);
      }
    }
    return _blindWhy(r, i);
  }

  static String _colour(Mark m) => switch (m) {
    Mark.correct => tr.sharedMarkRight,
    Mark.present => tr.sharedMarkWrong,
    Mark.absent => tr.learnColourGrey,
  };

  /// a, b and c.
  static String _and(List<String> xs) => xs.length <= 1
      ? xs.join()
      : tr.learnAnd(xs.sublist(0, xs.length - 1).join(', '), xs.last);

  /// The colour tile [i] of [guess] has when the word is [word].
  static Mark _markOf(String word, String guess, int i) {
    final ch = guess[i];
    if (word[i] == ch) return Mark.correct;
    if (ch.allMatches(guess).length == 1) {
      return word.contains(ch) ? Mark.present : Mark.absent;
    }
    return evaluate(word, guess)[i];
  }

  /// Why tile [i] of blind guess [r] has its colour, or what it can still
  /// be: the colours are not shown, so the reason is worked from the counts
  /// (a tile they settle), the pencil (a tile the player marked) or the words
  /// that fit (a tile still open).
  String _blindWhy(int r, int i) {
    try {
      final row = game.rows[r];
      final ch = row.word[i];
      final facts = game.facts;
      final fx = facts.tile(r, i);
      if (fx != null) {
        // the obvious rules say it in a sentence; what only the exact logic
        // settles is shown by the fewest guesses that already force it
        final why = facts.why(r, i);
        if (why != null) return why;
        final from = [for (final x in facts.forcingRows(r, i)) '${x + 1}'];
        if (from.isEmpty) return tr.learnBlindNoOther(_colour(fx));
        return from.length == 1
            ? tr.learnBlindForcedOne(_colour(fx), from[0])
            : tr.learnBlindForcedMany(_colour(fx), _and(from));
      }
      final pool = game.pool;
      final pm = game.shownAt(r, i);
      if (pm != null) {
        final mine = tr.learnBlindMine(ch, _colour(pm));
        if (game.wrongAt(r, i)) {
          final with_ = game.conflictAt(r, i);
          if (with_ == null) return tr.learnBlindDoNotFit(mine);
          if (with_.isEmpty) return tr.learnBlindCannot(mine);
          final others = [
            for (final (q, j) in with_)
              tr.learnBlindOtherTile(
                game.shownAt(q, j)?.name ?? 'other',
                game.rows[q].word[j],
                q + 1,
              ),
          ];
          return tr.learnBlindTogether(mine, _and(others));
        }
        final k = _count(pool, (x) => _markOf(x, row.word, i) == pm);
        return k == 0
            ? tr.learnBlindFitsNone(mine, _n(pool.length))
            : tr.learnBlindCanBe(
                mine,
                _n(k),
                _n(pool.length),
                _pc(k / pool.length),
              );
      }
      final here = _count(pool, (x) => x[i] == ch);
      final elsewhere = _count(
        pool,
        (x) => _markOf(x, row.word, i) == Mark.present,
      );
      final none = pool.length - here - elsewhere;
      final twice = ch.allMatches(row.word).length > 1;
      final open = twice ? tr.learnBlindOpenTwice : tr.learnBlindOpen;
      return open(
        _n(pool.length),
        _n(here),
        ch,
        i + 1,
        _n(elsewhere),
        _n(none),
      );
    } catch (e) {
      appLog.w('learn', 'could not explain a tile: ${e.runtimeType}');
      return tr.learnNoExplanation;
    }
  }

  /// The marks of a guess as text: letters g, y, x, or the two counts in blind.
  String _label(MasterRow r) => game.blind
      ? tr.learnBlindCounts(r.green, r.yellow)
      : r.marks
            .map(
              (m) => switch (m) {
                Mark.correct => 'g',
                Mark.present => 'y',
                Mark.absent => 'x',
              },
            )
            .join();
}

/// 12345 as 12,345.
String _n(int v) {
  final s = v.abs().toString();
  final b = StringBuffer(v < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

/// A chance as a percent.
String _pc(double p) {
  final x = p * 100;
  final d = x < 1 ? 2 : (x < 10 ? 1 : 0);
  return '${x.toStringAsFixed(d)}%';
}

/// A small pill button: hairline edge, no fill.
class _Pill extends StatelessWidget {
  const _Pill(this.label, {super.key, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(3),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          border: Border.all(color: c.outline, width: hairlineWidth),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Text(label, style: const TextStyle(fontSize: captionSize)),
      ),
    );
  }
}

/// A letter tile of a blind board: its colour is the pencil's (none is an
/// outline), a dot in its top right corner says the helper set it, and a tap
/// marks it.
class _BlindTile extends StatelessWidget {
  const _BlindTile(
    this.ch, {
    super.key,
    this.seed,
    required this.mark,
    required this.helper,
    this.fixed = false,
    this.wrong = false,
    this.seen,
    required this.size,
    this.onTap,
    this.onInfo,
    this.infoKey,
  });
  final String ch;
  final int? seed;
  final Mark? mark;
  final bool helper;

  /// Whether the counts set the colour: its info dot is the helper's dot.
  final bool fixed;
  final bool wrong;
  final Mark? seen;
  final double size;
  final VoidCallback? onTap;

  /// Opens why the tile has its colour: the tile then carries an info dot.
  final VoidCallback? onInfo;
  final Key? infoKey;

  @override
  Widget build(BuildContext context) {
    // a colour given or taken off by hand flips as on the game's boards
    final tile = FlipReveal(
      value: mark,
      duration: Flips.quick,
      markOf: (v) => v as Mark?,
      sounding: true,
      builder: (context, v) => MarkTile(
        ch,
        seed: seed,
        mark: v as Mark?,
        size: size,
        onTap: onTap,
        helper: helper,
        wrong: wrong,
        seen: seen,
      ),
    );
    final m = mark;
    if (onInfo == null || m == null) return tile;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          tile,
          Positioned(
            top: 0,
            right: 0,
            child: _TileInfoDot(
              key: infoKey,
              mark: m,
              fixed: fixed,
              tile: size,
              onOpen: onInfo!,
            ),
          ),
        ],
      ),
    );
  }
}

/// The small round "i" in the corner of a coloured tile of a blind board: it
/// opens why the tile has its colour. The info dot of the app (`PlaceDot`,
/// `InfoDot`), at the size of a tile's corner: solid on a tile the counts
/// set, where it stands for the helper's dot, faint on one the player marked.
class _TileInfoDot extends StatefulWidget {
  const _TileInfoDot({
    super.key,
    required this.mark,
    required this.fixed,
    required this.tile,
    required this.onOpen,
  });
  final Mark mark;
  final bool fixed;
  final double tile;
  final VoidCallback onOpen;

  @override
  State<_TileInfoDot> createState() => _TileInfoDotState();
}

class _TileInfoDotState extends State<_TileInfoDot> {
  Offset? _down;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final (_, fg) = markColors(c, widget.mark);
    final dot = (widget.tile * .28).clamp(8.0, 12.0);
    // a target larger than the dot, and never more than the tile's corner
    final hit = min(widget.tile * .55, dot + 12);
    return Semantics(
      button: true,
      label: tr.learnWhyThisColour,
      // a Listener, as the place dot of a themed row: it does not wait for
      // any other gesture, and standing over the tile it keeps the tap from
      // changing the tile's colour
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) => _down = e.position,
        onPointerUp: (e) {
          final d = _down;
          _down = null;
          if (d != null && (e.position - d).distance <= kTouchSlop) {
            widget.onOpen();
          }
        },
        onPointerCancel: (_) => _down = null,
        child: SizedBox(
          width: hit,
          height: hit,
          child: Align(
            alignment: Alignment.topRight,
            child: Container(
              margin: const EdgeInsets.only(top: 2, right: 2),
              width: dot,
              height: dot,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                // on a tile the counts set it is the helper's dot, in its colour
                color: widget.fixed
                    ? helperDotColor(c)
                    : fg.withValues(alpha: .25),
              ),
              child: Text(
                'i',
                style: TextStyle(
                  fontSize: dot * .7,
                  height: 1,
                  fontStyle: FontStyle.italic,
                  fontWeight: FontWeight.bold,
                  color: widget.fixed ? c.surface : fg,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
