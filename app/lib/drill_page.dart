import 'haptics.dart';

import 'dart:math';

import 'package:flutter/material.dart';

import 'drill.dart';
import 'drill_calc.dart';
import 'earned_rows.dart';
import 'l10n/tr.dart';
import 'review_text.dart';
import 'learn_log.dart';
import 'learn_text.dart';
import 'logic.dart';
import 'main.dart';
import 'modes.dart';
import 'store.dart' show Achievement;
import 'typing_keys.dart';
import 'ui.dart';
import 'words.dart';

/// Choose the best, or (with [LearnKind.closing]) the endgame: which of four
/// guesses is most likely to win in the tries left:
/// a position is shown (the guesses so far with their colours
/// and how many words still fit) with four words to choose from, and the job is
/// to pick the one that tells the words apart best. After each pick it says
/// which was best and why. A round is [drillRoundLength] positions; the next one
/// is worked out while the last is answered. Not scored and not kept in the
/// history, as learn mode is not.
class DrillPage extends StatefulWidget {
  const DrillPage({
    super.key,
    required this.bank,
    this.kind = LearnKind.choose,
    this.seed,
    this.onRound,
  });
  final WordBank bank;

  /// Which drill: positions from play, or the opening guess.
  final LearnKind kind;

  /// Fixes the positions drawn, for a test; null draws at random.
  final int? seed;

  /// Called with each finished round.
  final void Function(DrillRound round)? onRound;

  @override
  State<DrillPage> createState() => _DrillPageState();
}

class _DrillPageState extends State<DrillPage> {
  late final _rng = Random(widget.seed);
  late final int length = appState.learnLength;

  final _answers = <DrillAnswer>[];
  DrillQuestion? question;
  Future<DrillQuestion?>? _next;
  DrillOption? picked;
  bool failed = false;
  bool done = false;

  /// Whether the groups of every option are laid out below the verdict, and
  /// the walks it shows (worked out when first asked for).
  bool _calc = false;
  Map<DrillOption, GroupWalk>? _walks;

  /// The achievements the finished round earned.
  List<Achievement> _earned = const [];

  @override
  void initState() {
    super.initState();
    _begin();
  }

  bool get _closing => widget.kind == LearnKind.closing;
  static const int _total = drillRoundLength;

  Future<DrillQuestion?> _build() => _closing
      ? buildClosingQuestion(
          bank: widget.bank,
          length: length,
          draw: appState.learnDraw,
          rng: _rng,
          mastermind: appState.learnMode == GameMode.mastermind,
        )
      : buildDrillQuestion(
          bank: widget.bank,
          length: length,
          draw: appState.learnDraw,
          rng: _rng,
        );

  void _begin() {
    _answers.clear();
    question = null;
    picked = null;
    _calc = false;
    _walks = null;
    failed = false;
    done = false;
    _earned = const [];
    _next = _build();
    _show();
  }

  /// Puts the prefetched position on screen and starts the one after it.
  Future<void> _show() async {
    final q = await _next;
    if (!mounted) return;
    setState(() {
      question = q;
      failed = q == null;
      picked = null;
      _calc = false;
      _walks = null;
    });
    if (q != null && _answers.length + 1 < _total) _next = _build();
  }

  void _pick(DrillOption o) {
    final q = question;
    if (q == null || picked != null) return;
    // a right answer is a firm click, a wrong one the knock of a refused word
    Haptics.fire(q.isRight(o) ? Haptic.submit : Haptic.reject);
    setState(() {
      picked = o;
      _answers.add(DrillAnswer(o.word, o.skill, q.isRight(o)));
    });
  }

  void _forward() {
    if (_answers.length >= _total) {
      final round = _round();
      final earned = appState.recordLearn(
        round.toEvent(DateTime.now().toIso8601String().substring(0, 10)),
      );
      widget.onRound?.call(round);
      setState(() {
        done = true;
        _earned = earned;
      });
      return;
    }
    setState(() {
      question = null;
      picked = null;
      _calc = false;
      _walks = null;
    });
    _show();
  }

  DrillRound _round() => DrillRound(
    widget.bank.language.code,
    length,
    List.of(_answers),
    kind: widget.kind,
    mode: appState.learnMode,
  );

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final lang = widget.bank.language.name.toLowerCase();
    final n = min(_answers.length + (picked == null ? 1 : 0), _total);
    final head =
        '${_closing ? tr.reviewClosing : tr.reviewChooseBest} · $lang · $length';
    return Focus(
      autofocus: true,
      onKeyEvent: (_, e) => handleChoiceKey(
        e,
        count: question?.options.length ?? 0,
        answered: picked != null,
        pick: (i) => _pick(question!.options[i]),
        next: _forward,
      ),
      child: Scaffold(
        appBar: AppBar(
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              FlagBadge(widget.bank.language.flag, size: 16),
              const SizedBox(width: 8),
              // the graduation hat: this is learn
              TablerIcon(
                'school',
                size: headerIconSize,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  done ? head : tr.reviewHeadOf(head, n, _total),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, letterSpacing: 1.5),
                ),
              ),
            ],
          ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(19, 4, 19, 24),
                children: done ? _summary(c) : _body(c),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _body(ColorScheme c) {
    final q = question;
    final dim = TextStyle(
      fontSize: captionSize,
      color: c.onSurface.withValues(alpha: dimAlpha),
    );
    if (failed) {
      return [Caption(tr.reviewNoPosition)];
    }
    if (q == null) {
      return [Caption(tr.reviewFindingPosition)];
    }
    final p = picked;
    final fits = q.eligible.length;
    return [
      Caption(
        q.splits
            ? tr.reviewAskSplit
            : q.closing
            ? tr.reviewAskWin(q.triesLeft ?? 1)
            : tr.reviewAskApart(thingKind(appState.learnMode)),
      ),
      const SizedBox(height: 12),
      LayoutBuilder(
        builder: (context, box) {
          const gap = 6.0;
          final blind = appState.learnMode == GameMode.blind;
          final slots = length + (blind ? 3 : 0);
          final size = min(44.0, (box.maxWidth - gap * (slots - 1)) / slots);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var g = 0; g < q.guesses.length; g++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      for (var i = 0; i < length; i++) ...[
                        if (i > 0) const SizedBox(width: gap),
                        MarkTile(
                          q.guesses[g][i],
                          // blind shows the counts, not the tile colours
                          mark: blind ? null : q.marks[g][i],
                          size: size,
                        ),
                      ],
                      if (blind) ...[
                        const SizedBox(width: gap * 2),
                        for (final m in [Mark.correct, Mark.present]) ...[
                          MarkTile(
                            '${q.marks[g].where((x) => x == m).length}',
                            mark: m,
                            size: size,
                          ),
                          const SizedBox(width: 2),
                        ],
                      ],
                    ],
                  ),
                ),
            ],
          );
        },
      ),
      const SizedBox(height: 6),
      Text(
        tr.reviewFitsClues(thingKind(appState.learnMode), fits),
        key: const ValueKey('drill-fits'),
        style: dim,
      ),
      const SizedBox(height: 14),
      for (var i = 0; i < q.options.length; i++) _option(c, q, q.options[i], i),
      if (p != null) ...[
        const SizedBox(height: 10),
        _verdict(c, q, p, dim),
        const SizedBox(height: 4),
        if (!q.closing)
          TextButton(
            key: const ValueKey('drill-calc'),
            onPressed: () => setState(() {
              _calc = !_calc;
              _walks ??= {for (final o in q.options) o: q.walk(o)};
            }),
            child: Text(_calc ? tr.reviewHideGroups : tr.reviewShowGroups),
          ),
        if (_calc) _calculations(c, q, dim),
        const SizedBox(height: 10),
        FilledButton(
          key: const ValueKey('drill-next'),
          onPressed: _forward,
          child: Text(
            _answers.length >= _total ? tr.reviewSeeResult : tr.reviewNext,
          ),
        ),
      ],
    ];
  }

  /// The groups of every option, step by step: the colours the words in a group
  /// would show, how many there are, the chance the answer is in the group, the
  /// bits learning that gains, and what the group adds to the words left.
  Widget _calculations(ColorScheme c, DrillQuestion q, TextStyle dim) {
    final n = q.eligible.length;
    return Column(
      key: const ValueKey('drill-calculations'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr.reviewGroupsHelp(n, q.bestBits.toStringAsFixed(2)), style: dim),
        for (final o in q.options) ...[
          const SizedBox(height: 14),
          _walk(c, q, o, _walks![o]!, dim),
        ],
      ],
    );
  }

  Widget _walk(
    ColorScheme c,
    DrillQuestion q,
    DrillOption o,
    GroupWalk w,
    TextStyle dim,
  ) {
    const shown = 6;
    final top = w.groups.take(shown).toList();
    final landed = w.landed;
    final extra = landed != null && !top.contains(landed) ? landed : null;
    final rest = w.groups.skip(shown).where((g) => g != extra).toList();
    final restWords = rest.fold<int>(0, (s, g) => s + g.words.length);
    final isBest = q.isRight(o);
    return Column(
      key: ValueKey('drill-walk-${o.word}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          isBest ? tr.reviewTheBest(o.word) : o.word,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: isBest ? c.secondary : c.onSurface,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          tr.reviewWalkSums(
            w.groups.length,
            w.expectedLeft.toStringAsFixed(1),
            w.words,
            w.expectedBits.toStringAsFixed(2),
            q.bestBits.toStringAsFixed(2),
            w.skill(q.bestBits).round(),
          ),
          key: ValueKey('drill-sums-${o.word}'),
          style: dim,
        ),
        const SizedBox(height: 6),
        for (final g in top) _group(c, o.word, g, dim),
        if (extra != null) _group(c, o.word, extra, dim),
        if (rest.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              tr.reviewMoreGroups(
                rest.length,
                tr.reviewThingCount(thingKind(appState.learnMode), restWords),
              ),
              style: dim,
            ),
          ),
      ],
    );
  }

  Widget _group(ColorScheme c, String guess, GroupLine g, TextStyle dim) {
    final words = g.words.take(4).join(', ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (var i = 0; i < guess.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 2),
                  child: MarkTile(guess[i], mark: g.marks[i], size: 16),
                ),
            ],
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr.reviewGroupSums(
                    tr.reviewThingCount(
                      thingKind(appState.learnMode),
                      g.words.length,
                    ),
                    (g.chance * 100).toStringAsFixed(1),
                    g.bits.toStringAsFixed(2),
                    g.share.toStringAsFixed(2),
                  ),
                  style: const TextStyle(fontSize: captionSize),
                ),
                Text(
                  g.holdsAnswer
                      ? tr.reviewAnswerHere(
                          '$words${g.words.length > 4 ? ', …' : ''}',
                        )
                      : '$words${g.words.length > 4 ? ', …' : ''}',
                  style: g.holdsAnswer
                      ? TextStyle(fontSize: captionSize, color: c.primary)
                      : dim,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _option(ColorScheme c, DrillQuestion q, DrillOption o, int i) {
    final p = picked;
    final isPicked = identical(p, o);
    final isBest = p != null && q.isRight(o);
    final fill = isBest
        ? c.secondaryContainer
        : isPicked
        ? c.errorContainer
        : c.surfaceContainerHighest;
    final faded = p != null && !isPicked && !isBest;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: OutlinedButton(
        key: ValueKey('drill-option-$i'),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          backgroundColor: fill,
          disabledBackgroundColor: fill,
          shape: const RoundedRectangleBorder(),
          alignment: Alignment.centerLeft,
        ),
        onPressed: p == null ? () => _pick(o) : null,
        child: Row(
          children: [
            Expanded(
              child: Text(
                o.word,
                style: TextStyle(
                  fontSize: 20,
                  letterSpacing: 2,
                  color: faded
                      ? c.onSurface.withValues(alpha: dimAlpha)
                      : c.onSurface,
                ),
              ),
            ),
            if (p != null)
              Text(
                q.splits
                    ? _best(
                        isBest,
                        tr.reviewValueLeft((o.left ?? 0).toStringAsFixed(1)),
                      )
                    : q.closing
                    ? _best(
                        isBest,
                        tr.reviewOptWins(((o.win ?? 0) * 100).round()),
                      )
                    : isBest
                    ? tr.reviewOptBest('${o.skill.round()}')
                    : tr.reviewValueSkill('${o.skill.round()}'),
                style: TextStyle(
                  fontSize: captionSize,
                  fontWeight: isBest ? FontWeight.bold : null,
                  color: isBest ? c.onSecondaryContainer : c.onSurface,
                ),
              ),
          ],
        ),
      ),
    );
  }

  static String _best(bool best, String value) =>
      best ? tr.reviewOptBest(value) : value;

  Widget _verdict(
    ColorScheme c,
    DrillQuestion q,
    DrillOption p,
    TextStyle dim,
  ) {
    final right = q.isRight(p);
    final lines = q.closing ? q.closingLines(p) : learnWhy(q.report(p));
    final bestWord = q.options.firstWhere(q.isRight).word;
    return Column(
      key: const ValueKey('drill-verdict'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          right
              ? (q.splits
                    ? tr.reviewRightSplit
                    : q.closing
                    ? tr.reviewRightWin
                    : tr.reviewRightBetter)
              : tr.reviewNotTheBest(bestWord),
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: right ? c.secondary : c.error,
          ),
        ),
        for (final line in lines)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(line, style: dim),
          ),
      ],
    );
  }

  List<Widget> _summary(ColorScheme c) {
    final round = _round();
    return [
      const SizedBox(height: 12),
      Text(
        tr.reviewRightOf(round.right, _total),
        key: const ValueKey('drill-score'),
        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 6),
      Text(
        tr.reviewAverageSkill(round.averageSkill.round()),
        key: const ValueKey('drill-average'),
      ),
      const SizedBox(height: 16),
      for (var i = 0; i < _answers.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Text(
            tr.reviewSummaryRow(
              i + 1,
              _answers[i].word,
              _answers[i].skill.round(),
            ),
            style: TextStyle(
              color: _answers[i].right ? c.secondary : c.onSurface,
            ),
          ),
        ),
      if (_earned.isNotEmpty) ...[
        const SizedBox(height: 16),
        EarnedRows(_earned),
      ],
      const SizedBox(height: 16),
      FilledButton(
        key: const ValueKey('drill-again'),
        onPressed: () => setState(_begin),
        child: Text(tr.reviewAnotherRound),
      ),
    ];
  }
}
