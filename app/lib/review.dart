import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_log.dart';
import 'analysis_worker.dart';
import 'behaviour_popup.dart';
import 'earned_rows.dart';
import 'equations.dart' show faceOf;
import 'game_timer.dart' show formatElapsed, formatStepTime;
import 'given_rows.dart';
import 'history.dart';
import 'l10n/tr.dart';
import 'logic.dart';
import 'playstyle.dart';
import 'review_maths.dart';
import 'review_plots.dart';
import 'store.dart' show Achievement;
import 'review_text.dart';
import 'ui.dart';
import 'wiki_links.dart';
import 'words.dart';

/// The icon of a guess type in the review table: smaller than the row, so it
/// never makes the row taller.
const typeIconSize = 16.0;

/// What a review of a practice game says where skill, luck and risk would be.
class NotScoredNote extends StatelessWidget {
  const NotScoredNote({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Column(
      key: const ValueKey('not-scored'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Caption(tr.reviewNotScored),
        const SizedBox(height: 4),
        Text(
          tr.reviewNotScoredWhy,
          style: TextStyle(
            fontSize: captionSize,
            color: c.onSurface.withValues(alpha: dimAlpha),
          ),
        ),
      ],
    );
  }
}

/// Everything the review needs about one finished game.
class GameRecord {
  const GameRecord({
    required this.bank,
    required this.length,
    required this.poolSize,
    required this.answer,
    required this.guesses,
    required this.marks,
    required this.metrics,
    required this.befores,
    required this.finalEligible,
    required this.won,
    this.tries = 0,
    this.weights,
    this.analysis,
    this.kind,
    this.daily = false,
    this.blind = false,
    this.lockdown = false,
    this.luckless = false,
    this.earned = const [],
    this.earnedPaid = const {},
    this.earnedFull = const {},
    this.earnedHinted = false,
    this.ms,
    this.stepMs = const [],
    this.unscored = false,
    this.theirName,
    this.given = const [],
  });

  /// The words a rescue opened with, in play before the first guess.
  final List<String> given;

  /// How long each step took in milliseconds (null for one not known); empty
  /// when none is.
  final List<int?> stepMs;

  /// The friend whose game this is, when it is a shared game's review: its
  /// text then speaks of their guesses by name, never of "you". Null for the
  /// player's own game.
  final String? theirName;

  /// Whether the game was practice: it has no skill, luck or risk to show.
  final bool unscored;

  /// How long the game took in milliseconds of play; null when not known.
  final int? ms;

  /// What the game earned, when it is a game from the history (the end panel
  /// of a game just played lists it itself).
  final List<Achievement> earned;

  /// The lex each of [earned] paid, those that paid nothing for a full balance,
  /// and whether a hint was used (see [EarnedInGame]).
  final Map<String, int> earnedPaid;
  final Set<String> earnedFull;
  final bool earnedHinted;

  /// Whether the replies had no chance in them (the mastermind that kept the
  /// largest pool): there is no luck to show.
  final bool luckless;

  /// Whether the game was lockdown: only guesses that keep the greens were
  /// allowed, so skill is measured against those.
  final bool lockdown;

  /// Whether the game was blind: its guesses told only how many letters were
  /// right, so the words left and the scores go by those counts.
  final bool blind;

  final WordBank bank;
  final int length;

  /// How the answer was drawn, and whether it was a daily: for the sentences on
  /// the chances in the skill and luck sections. Null when not known.
  final DrawKind? kind;
  final bool daily;

  /// The answer pool this game was played with.
  final int poolSize;
  final String answer;
  final List<String> guesses;
  final List<List<Mark>> marks;
  final List<GuessMetrics> metrics;

  /// The words still possible before each guess.
  final List<List<String>> befores;

  /// The words still possible after the last guess.
  final List<String> finalEligible;
  final bool won;

  /// How many tries the game allowed (0 when not known).
  final int tries;

  /// The law the answer was drawn by, as weights; null when every possible
  /// word was as likely as the next.
  final Map<String, int>? weights;

  /// The best picks for each guess, if they were already being worked out
  /// while the game was played (null for a guess that needs none).
  final List<Future<Landscape>?>? analysis;

  int get initial => befores.first.length;
  List<String> afterOf(int i) =>
      i + 1 < befores.length ? befores[i + 1] : finalEligible;
}

/// Steps back through a finished game, one guess at a time: the four numbers of
/// the guess (skill, luck, risk, bits), the board with its table, the plot of
/// how the guess could have come out, three lists of picks side by side, and the
/// bits gained over the game. The alternatives are worked out here, after the
/// game, one step after another.
class ReviewPage extends StatefulWidget {
  const ReviewPage({super.key, required this.record, this.initialStep = 0});
  final GameRecord record;
  final int initialStep;

  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  GameRecord get r => widget.record;

  /// The info-dot texts, named for a friend's game.
  Map<String, String> get _tips => blockTipsFor(r.theirName);

  /// The title of guess [i]: "your third guess", or "name's third guess".
  String _guessTitle(int i) => r.theirName == null
      ? tr.reviewYourGuess(ordinal(i + 1))
      : tr.reviewTheirGuess(ordinal(i + 1), r.theirName!);
  late int step = widget.initialStep.clamp(0, r.guesses.length - 1);
  final _scroll = ScrollController();

  /// Goes to guess [i], and back to the top of the page, as a new page; a tap on
  /// a row of the table keeps the page where it is ([top] false).
  void _go(int i, {bool top = true}) {
    setState(() => step = i);
    if (top && _scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  final picks = <int, List<Recommendation>>{};

  /// How every guess scored, per step.
  final landscapes = <int, Landscape>{};

  /// How common each word the game accepts is (its weight in the list).
  late final Map<String, int> _weight = {
    for (final (i, w) in r.bank.guessable(r.length).indexed)
      w: r.bank.guessWeights(r.length)[i],
  };

  static const _listed = 3;

  /// The last try: there is nothing left to learn from a guess, so only words
  /// that fit the clues are worth naming.
  bool _isFinalTry(int i) => r.tries > 0 && i == r.tries - 1;

  @override
  void initState() {
    super.initState();
    _analyse();
  }

  /// The metrics of guess [i], with skill and risk measured against the best
  /// real guess once the analysis of that step has found it.
  GuessMetrics metric(int i) {
    final m = r.metrics[i];
    final land = landscapes[i];
    return land == null ? m : m.withLandscape(land);
  }

  /// The chance each of [fits] is the answer: equal, or by the weights of the
  /// law the game drew its answer by.
  List<double> _chances(List<String> fits) {
    final w = r.weights;
    if (w == null) return List.filled(fits.length, 1 / fits.length);
    int weightOf(String x) => max(w[x] ?? 1, 1);
    final total = fits.fold<int>(0, (a, x) => a + weightOf(x));
    return [for (final x in fits) weightOf(x) / total];
  }

  /// The bits it takes to find the answer from the start.
  double get _needed {
    final first = r.befores.first;
    final at = first.indexOf(r.answer);
    if (at < 0) return log(max(first.length, 1)) / ln2;
    return bitsOf(_chances(first)[at]);
  }

  Future<void> _analyse() async {
    final guessable = r.bank.guessable(r.length);
    // steps read from a kept opening, whose luckiest guesses are still to do
    final unlucky = <Future<void> Function()>[];
    for (var i = 0; i < r.guesses.length; i++) {
      final finalTry = _isFinalTry(i);
      if (finalTry) {
        final fits = r.befores[i];
        final win = lastTryWeights(fits, (w) => max(r.weights?[w] ?? 1, 1));
        final total = fits.fold<int>(
          0,
          (a, w) => a + max(r.weights?[w] ?? 1, 1),
        );
        // the likeliest to win first, the more common first among equals
        final order = List.generate(fits.length, (k) => k)
          ..sort((a, b) {
            final c = win(fits[b]).compareTo(win(fits[a]));
            return c != 0 ? c : a.compareTo(b);
          });
        setState(
          () => picks[i] = [
            for (final k in order.take(_listed))
              Recommendation(
                fits[k],
                win(fits[k]) / total * 100,
                fits.length.toDouble(),
                true,
              ),
          ],
        );
      }
      final ready = r.analysis != null && i < r.analysis!.length
          ? r.analysis![i]
          : null;
      Future<Landscape> work({bool useDisk = true}) => analyseOffThread(
        r.befores[i],
        r.lockdown
            ? lockedGuesses(
                guessable,
                r.guesses.take(i).toList(),
                r.marks.take(i).toList(),
              )
            : guessable,
        weights: r.weights,
        answer: r.answer,
        blind: r.blind,
        useDisk: useDisk,
      );
      var land = await (ready ?? work());
      if (!mounted) return;
      // an opening kept on the disk has no luckiest guesses: they are worked
      // out after every step is shown (the big equations take minutes)
      if (land.partial) {
        unlucky.add(() async {
          final full = await work(useDisk: false);
          if (mounted) setState(() => landscapes[i] = full);
        });
      }
      setState(() {
        if (!finalTry) picks[i] = land.top;
        landscapes[i] = land;
      });
    }
    for (final later in unlucky) {
      if (!mounted) return;
      try {
        await later();
      } catch (e) {
        appLog.w('review', 'no luckiest guesses: ${e.runtimeType}');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final n = r.guesses.length;
    final last = step == n - 1;
    final m = metric(step);
    final top = picks[step];

    return Focus(
      autofocus: true,
      onKeyEvent: (_, e) {
        if (e is KeyUpEvent) return KeyEventResult.ignored;
        if (e.logicalKey == LogicalKeyboardKey.arrowRight && step < n - 1) {
          _go(step + 1);
        } else if (e.logicalKey == LogicalKeyboardKey.arrowLeft && step > 0) {
          _go(step - 1);
        } else {
          return KeyEventResult.ignored;
        }
        return KeyEventResult.handled;
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            r.theirName == null
                ? tr.gameReview
                : tr.reviewTheirButton(r.theirName!),
            style: barTitleStyle,
          ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                children: [
                  Expanded(
                    child: ListView(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(
                        pageMargin,
                        pageTopGap,
                        pageMargin,
                        16,
                      ),
                      children: [
                        _progress(c, n),
                        const SizedBox(height: 22),
                        Text(
                          _guessTitle(step),
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Caption(
                          r.bank.anyChar
                              ? tr.reviewEquationWas(r.answer)
                              : tr.reviewWordWas(r.answer),
                        ),
                        const SizedBox(height: 14),
                        if (r.unscored)
                          const NotScoredNote()
                        else ...[
                          Caption(tr.reviewWholeGame),
                          const SizedBox(height: 6),
                          _pills(c),
                        ],
                        if (r.ms != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Caption(tr.reviewTime(formatElapsed(r.ms!))),
                          ),
                        EarnedInGame(
                          r.earned,
                          paid: r.earnedPaid,
                          full: r.earnedFull,
                          hinted: r.earnedHinted,
                        ),
                        const SizedBox(height: 16),
                        _board(c),
                        const SizedBox(height: 18),
                        ..._quality(c, m),
                        ..._maths(c, m, top),
                        _bits(c, m),
                        const SizedBox(height: 18),
                        _picks(c, m, top),
                        const SizedBox(height: 18),
                        _frequency(c),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      pageMargin,
                      8,
                      pageMargin,
                      12,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: step == 0 ? null : () => _go(step - 1),
                            child: Text(tr.reviewBack),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            onPressed: last
                                ? () => Navigator.pop(context)
                                : () => _go(step + 1),
                            child: Text(last ? tr.reviewDone : tr.reviewNext),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// One segment per guess, the current one in the accent colour; tap to jump.
  Widget _progress(ColorScheme c, int n) => Row(
    children: [
      for (var i = 0; i < n; i++) ...[
        if (i > 0) const SizedBox(width: 4),
        Expanded(
          child: GestureDetector(
            onTap: () => _go(i),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Container(
                height: 4,
                decoration: BoxDecoration(
                  color: i == step
                      ? c.primary
                      : (i < step
                            ? c.onSurface.withValues(alpha: .45)
                            : c.outlineVariant),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
        ),
      ],
    ],
  );

  /// The four numbers of the guess, each a pill that explains itself on tap.
  Widget _pills(ColorScheme c) {
    final all = [for (var i = 0; i < r.guesses.length; i++) metric(i)];
    final ready = all.every((m) => m.ready);
    double mean(double Function(GuessMetrics) f) =>
        all.fold<double>(0, (a, m) => a + f(m)) / all.length;
    final risks = [
      for (final m in all)
        if (m.risk != null) m.risk!,
    ];
    final skill = mean((m) => m.skill), luck = mean((m) => m.luck);
    final risk = risks.isEmpty
        ? null
        : risks.fold<double>(0, (a, b) => a + b) / risks.length;
    final bits = all.fold<double>(0, (a, m) => a + m.gain);
    Widget pill(String which, String value) => Expanded(
      child: InkWell(
        key: ValueKey('pill-$which'),
        borderRadius: BorderRadius.circular(8),
        onTap: () => showMeasureHelp(context, which, theirName: r.theirName),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: c.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            children: [
              Text(
                value,
                key: ValueKey('pill-value-$which'),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: metricColor(c, which),
                ),
              ),
              // made smaller when the pill is too narrow for the word
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  measureName(which),
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: captionSize,
                    letterSpacing: .4,
                    color: c.onSurface.withValues(alpha: dimAlpha),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Row(
      children: [
        pill('skill', ready ? '${skill.round()}' : '…'),
        const SizedBox(width: 8),
        pill('luck', r.luckless ? '–' : signedLuck(luck)),
        const SizedBox(width: 8),
        pill('risk', !ready ? '…' : (risk == null ? '–' : '${risk.round()}')),
        const SizedBox(width: 8),
        pill('bits', bits.toStringAsFixed(2)),
      ],
    );
  }

  /// A chevron for luck: one for a little, two for a lot, up or down.
  Widget _luckChevrons(ColorScheme c, double luck, bool strong) {
    final a = luck.abs();
    if (a < 10) return const SizedBox(width: 14);
    final name = a >= 50
        ? (luck > 0 ? 'chevrons-up' : 'chevrons-down')
        : (luck > 0 ? 'chevron-up' : 'chevron-down');
    return TablerIcon(name, size: 14, color: luckColor(c));
  }

  /// A column heading on one line, made smaller when its column is too narrow.
  Widget _fit(Widget child) => Padding(
    padding: const EdgeInsets.only(left: 3),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: child,
    ),
  );

  /// The board with the table beside it. Guesses after the current step stay
  /// blank, so stepping through gives nothing away.
  Widget _board(ColorScheme c) {
    // each as wide as its heading, with a gap before it
    const wordsW = 36.0,
        skillW = 42.0,
        riskW = 42.0,
        timeW = 34.0,
        typeW = 34.0;
    const gap = 2.0;
    const padX = 4.0, padY = 7.0;
    final head = TextStyle(
      fontSize: captionSize,
      letterSpacing: -.5,
      height: 1.2,
      color: c.onSurface.withValues(alpha: dimAlpha),
    );
    Widget cell(
      String t, {
      bool strong = false,
      bool dimmed = false,
      Color? color,
      Key? key,
    }) => Text(
      t,
      key: key,
      maxLines: 1,
      softWrap: false,
      // a count of five digits runs a little into the gap after it
      overflow: TextOverflow.visible,
      textAlign: TextAlign.right,
      style: TextStyle(
        fontSize: captionSize,
        height: 1.3,
        fontWeight: strong ? FontWeight.bold : FontWeight.normal,
        color: color != null
            ? (strong ? color : color.withValues(alpha: dimmed ? .5 : .75))
            : strong
            ? c.primary
            : c.onSurface.withValues(alpha: dimmed ? .4 : .55),
      ),
    );

    return LayoutBuilder(
      builder: (context, box) {
        final area =
            box.maxWidth -
            wordsW -
            skillW -
            riskW -
            timeW -
            typeW -
            8 -
            padX * 2;
        // a blind row has two count squares after its tiles, 8 from them
        final tile = r.blind
            ? min(30.0, (area - gap * (r.length + 1) - 8) / (r.length + 2))
            : min(30.0, (area - gap * (r.length - 1)) / r.length);
        final realMarks = [
          if (r.blind)
            for (final w in r.guesses) evaluate(r.answer, w),
        ];
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: padX),
              child: Row(
                children: [
                  const Spacer(),
                  SizedBox(
                    width: wordsW,
                    child: _fit(
                      Text(
                        tr.reviewColLeft,
                        textAlign: TextAlign.right,
                        style: head,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: skillW,
                    child: _fit(
                      Text(
                        tr.reviewColSkill,
                        key: const ValueKey('head-skill'),
                        textAlign: TextAlign.right,
                        style: head.copyWith(color: skillColor(c)),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: riskW,
                    child: _fit(
                      Text(
                        tr.reviewColRisk,
                        key: const ValueKey('head-risk'),
                        textAlign: TextAlign.right,
                        style: head.copyWith(color: riskColor(c)),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: timeW,
                    child: _fit(
                      Text(
                        tr.reviewColTime,
                        key: const ValueKey('head-time'),
                        textAlign: TextAlign.right,
                        style: head,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: typeW,
                    child: _fit(
                      Text(
                        tr.reviewColType,
                        key: const ValueKey('head-type'),
                        textAlign: TextAlign.right,
                        style: head,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            // (what a rescue opened with: no step of the player's)
            if (r.given.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(padX, padX, padX, padY),
                  child: GivenRows(
                    edge: padX,
                    child: Column(
                      children: [
                        for (final (n, w) in r.given.indexed)
                          Padding(
                            padding: EdgeInsets.only(bottom: gap),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (final (k, m) in evaluate(
                                  r.answer,
                                  w,
                                  plain: r.bank.language.code == 'en',
                                ).indexed)
                                  Padding(
                                    padding: EdgeInsets.only(
                                      right: k < r.length - 1 ? gap : 0,
                                    ),
                                    child: MarkTile(
                                      w[k],
                                      key: ValueKey('given-$n-$k'),
                                      seed: tileSeed('given', n, k),
                                      mark: m,
                                      size: tile,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            for (var i = 0; i < r.guesses.length; i++) ...[
              InkWell(
                key: ValueKey('row-$i'),
                borderRadius: BorderRadius.circular(6),
                onTap: () => _go(i, top: false),
                child: Container(
                  decoration: BoxDecoration(
                    color: i == step
                        ? c.primary.withValues(alpha: .08)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: padX,
                    vertical: padY,
                  ),
                  child: Row(
                    children: [
                      for (var k = 0; k < r.length; k++)
                        Padding(
                          padding: EdgeInsets.only(
                            right: k < r.length - 1 ? gap : 0,
                          ),
                          child: i <= step
                              ? MarkTile(
                                  r.guesses[i][k],
                                  seed: tileSeed(i, k),
                                  // a blind game's marks are counts, not places: the
                                  // review shows the real colours
                                  mark: r.blind
                                      ? realMarks[i][k]
                                      : r.marks[i][k],
                                  size: tile,
                                )
                              : MarkTile('', seed: tileSeed(i, k), size: tile),
                        ),
                      if (r.blind && i <= step) ...[
                        const SizedBox(width: 8),
                        for (final (n, m) in [
                          (
                            r.marks[i].where((x) => x == Mark.correct).length,
                            Mark.correct,
                          ),
                          (
                            r.marks[i].where((x) => x == Mark.present).length,
                            Mark.present,
                          ),
                        ]) ...[
                          if (m == Mark.present) SizedBox(width: gap),
                          CountSquare(
                            n,
                            m,
                            key: ValueKey(
                              'count-$i-${m == Mark.correct ? 'g' : 'y'}',
                            ),
                            size: tile,
                          ),
                        ],
                      ],
                      const Spacer(),
                      if (i <= step)
                        ..._rowCells(
                          c,
                          i,
                          wordsW,
                          skillW,
                          riskW,
                          timeW,
                          typeW,
                          cell,
                        )
                      else ...[
                        SizedBox(width: wordsW, child: cell('–', dimmed: true)),
                        SizedBox(width: skillW, child: cell('–', dimmed: true)),
                        SizedBox(width: riskW, child: cell('–', dimmed: true)),
                        SizedBox(width: timeW, child: cell('–', dimmed: true)),
                        SizedBox(width: typeW, child: cell('–', dimmed: true)),
                      ],
                    ],
                  ),
                ),
              ),
              if (i < r.guesses.length - 1)
                Divider(
                  height: 1,
                  color: c.outlineVariant.withValues(alpha: .5),
                ),
            ],
          ],
        );
      },
    );
  }

  List<Widget> _rowCells(
    ColorScheme c,
    int i,
    double wordsW,
    double skillW,
    double riskW,
    double timeW,
    double typeW,
    Widget Function(String, {bool strong, bool dimmed, Color? color, Key? key})
    cell,
  ) {
    final m = metric(i);
    final strong = i == step, dimmed = i < step;
    final b = m.ready
        ? behaviourOf(
            guessRowOf(i + 1, m),
            mastermind: widget.record.kind == DrawKind.dodging,
          )
        : null;
    return [
      SizedBox(
        width: wordsW,
        child: cell(
          '${m.after}',
          strong: strong,
          dimmed: dimmed,
          key: ValueKey('words-$i'),
        ),
      ),
      SizedBox(
        width: skillW,
        child: cell(
          m.ready ? m.skill.round().toString() : '…',
          strong: strong,
          dimmed: dimmed,
          color: skillColor(c),
          key: ValueKey('skill-$i'),
        ),
      ),
      SizedBox(
        width: riskW,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerRight,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              _luckChevrons(c, m.luck, strong),
              const SizedBox(width: 4),
              cell(
                !m.ready
                    ? '…'
                    : (m.risk == null ? '–' : m.risk!.round().toString()),
                strong: strong,
                dimmed: dimmed,
                color: riskColor(c),
                key: ValueKey('risk-$i'),
              ),
            ],
          ),
        ),
      ),
      // the time the step took, in seconds, minutes or hours
      SizedBox(
        width: timeW,
        child: cell(
          i < r.stepMs.length && r.stepMs[i] != null
              ? formatStepTime(r.stepMs[i]!)
              : '–',
          dimmed: true,
          key: ValueKey('time-$i'),
        ),
      ),
      // the type of the guess, its own column: tap it for what it is. The tap
      // is the icon and no more, so the row is no taller than a row without one
      SizedBox(
        width: typeW,
        child: !m.ready
            ? cell('…', dimmed: true)
            : Align(
                alignment: Alignment.centerRight,
                child: GestureDetector(
                  key: ValueKey('type-$i'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => showBehaviourPopup(
                    context,
                    guessRowOf(i + 1, m),
                    mastermind: widget.record.kind == DrawKind.dodging,
                    theirName: r.theirName,
                  ),
                  child: b == null
                      ? cell('·', strong: false, dimmed: true)
                      : TablerIcon(
                          b.icon,
                          size: typeIconSize,
                          color: behaviourColor(
                            c,
                            b.label,
                          ).withValues(alpha: dimmed ? .5 : 1),
                        ),
                ),
              ),
      ),
    ];
  }

  /// The plot of how the guess could have come out. On the last try nothing is
  /// left to learn, so it gives way to one plot of the words that fit. Nothing
  /// to plot when one word was left.
  List<Widget> _quality(ColorScheme c, GuessMetrics m) {
    final before = r.befores[step];
    if (before.length <= 1) return const [];
    if (_isFinalTry(step)) {
      return [
        EqualChancePlot(
          fitting: before.length,
          guessAt: before.indexOf(m.guess),
          luck: m.luck,
          winChance: m.winChance,
          chances: r.weights == null ? null : _chances(before),
          theirName: r.theirName,
          showLuck: !r.luckless,
        ),
        const SizedBox(height: 18),
      ];
    }
    final land = landscapes[step];
    final o = _outcomes.putIfAbsent(
      step,
      () => outcomesOf(before, m.guess, r.answer, r.weights, blind: r.blind),
    );
    return [
      GainPlot(
        key: ValueKey('gain-$step'),
        outcomes: o.outcomes,
        landed: o.landed,
        expected: m.expectedGain,
        best: land?.bestGain,
        word: m.guess,
        showLuck: !r.luckless,
      ),
      const SizedBox(height: 18),
    ];
  }

  final _outcomes = <int, ({List<Outcome> outcomes, int landed})>{};

  /// The skill, risk and luck of the guess worked out from the numbers on the
  /// plot, line by line.
  List<Widget> _maths(
    ColorScheme c,
    GuessMetrics m,
    List<Recommendation>? top,
  ) {
    String f1(double v) => v.toStringAsFixed(1);
    String f2(double v) => v.toStringAsFixed(2);
    String pc(double v) => '${f1(v)}%';
    Widget gap(Widget w) =>
        Padding(padding: const EdgeInsets.only(bottom: 18), child: w);
    final land = landscapes[step];
    final before = r.befores[step];
    // the chances the word was drawn by, which skill and luck are worked out
    // under, said once in each section
    final skillNote = r.kind == null
        ? null
        : r.blind
        ? '${skillDrawLine(r.kind!, daily: r.daily)} $blindLine'
        : skillDrawLine(r.kind!, daily: r.daily);
    final luckNote = r.kind == null
        ? null
        : luckDrawLine(r.kind!, daily: r.daily);
    if (before.length <= 1) {
      return [
        gap(
          MeasureBlock(
            title: tr.gameSkill,
            which: 'skill',
            tip: _tips['skill']!,
            rows: const [],
            result: (tr.reviewSkillOneWord, '${m.skill.round()}'),
            note: skillNote,
          ),
        ),
        gap(
          MeasureBlock(
            title: tr.gameRisk,
            which: 'risk',
            tip: _tips['risk']!,
            rows: const [],
            result: (tr.reviewRiskOneOutcome, '–'),
          ),
        ),
        if (!r.luckless)
          gap(
            MeasureBlock(
              title: tr.gameLuck,
              which: 'luck',
              tip: _tips['luck']!,
              rows: const [],
              result: (tr.reviewLuckOneOutcome, '0%'),
              note: luckNote,
            ),
          ),
      ];
    }
    if (_isFinalTry(step)) {
      return [
        gap(
          MeasureBlock(
            title: tr.gameSkill,
            which: 'skill',
            tip: _tips['skill']!,
            rows: [(tr.reviewChanceIsAnswer, pc(m.winChance * 100))],
            result: (tr.reviewSkillChanceFormula, '${m.skill.round()}'),
            note: skillNote,
          ),
        ),
        if (!r.luckless)
          gap(
            MeasureBlock(
              title: tr.gameLuck,
              which: 'luck',
              tip: _tips['luck']!,
              rows: const [],
              result: (tr.reviewLuckOutcomeFormula, luckText(m.luck)),
              note: luckNote,
            ),
          ),
      ];
    }
    final o = _outcomes
        .putIfAbsent(
          step,
          () =>
              outcomesOf(before, m.guess, r.answer, r.weights, blind: r.blind),
        )
        .outcomes;
    double share(bool Function(double gain) test) =>
        o.fold<double>(0, (a, x) => a + (test(x.gain) ? x.chance : 0)) * 100;
    final h = m.expectedGain;
    // (a gain within the tolerance is neither, as in D)
    final lessH = share((g) => g < h - riskTolerance),
        moreH = share((g) => g > h + riskTolerance);
    final lessG = share((g) => g < m.gain - 1e-9);
    final moreG = share((g) => g > m.gain + 1e-9);
    final d = max(0.0, m.rawRisk);
    final bestWord = top == null || top.isEmpty ? '' : top.first.word;
    final riskWord = land == null || land.riskiest.isEmpty
        ? ''
        : land.riskiest.first.word;
    final side = m.rawRisk > 10
        ? tr.reviewSideLess
        : m.rawRisk < -10
        ? tr.reviewSideMore
        : tr.reviewSideEven;
    final ready = land != null && m.ready;
    final noRisk = m.risk == null;
    return [
      gap(
        MeasureBlock(
          title: tr.gameSkill,
          which: 'skill',
          tip: _tips['skill']!,
          rows: [
            (tr.reviewExpectedGain, tr.reviewBitsValue(f2(h))),
            (
              bestWord.isEmpty
                  ? tr.reviewBestGuessH
                  : tr.reviewBestGuessHWord(bestWord),
              ready ? tr.reviewBitsValue(f2(land.bestGain)) : '…',
            ),
          ],
          result: (
            ready
                ? tr.reviewSkillFormulaNumbers(f2(h), f2(land.bestGain))
                : tr.reviewSkillFormula,
            ready ? f1(m.skill) : '…',
          ),
          note: skillNote,
        ),
      ),
      gap(
        MeasureBlock(
          title: tr.gameRisk,
          which: 'risk',
          tip: _tips['risk']!,
          rows: [
            (tr.reviewChanceLessExpected, pc(lessH)),
            (tr.reviewChanceMoreExpected, pc(moreH)),
            (tr.reviewLessMinusMore, pc(d)),
            (
              riskWord.isEmpty
                  ? tr.reviewRiskiestD
                  : tr.reviewRiskiestDWord(riskWord),
              ready ? pc(land.bestRisk) : '…',
            ),
          ],
          result: noRisk
              ? (tr.reviewRiskNothing, '–')
              // no guess gambles here: 0 of 0 is not a sum to show
              : land != null && land.bestRisk <= 0
              ? (tr.reviewRiskNothing, f1(m.risk!))
              : (
                  tr.reviewRiskFormula(f1(d), f1(land?.bestRisk ?? 0)),
                  f1(m.risk!),
                ),
          note: noRisk ? null : side,
        ),
      ),
      if (!r.luckless)
        gap(
          MeasureBlock(
            title: tr.gameLuck,
            which: 'luck',
            tip: _tips['luck']!,
            rows: [
              (tr.reviewChanceLessBits(f2(m.gain)), pc(lessG)),
              (tr.reviewChanceMoreBits(f2(m.gain)), pc(moreG)),
            ],
            result: (tr.reviewLuckFormula, luckText(m.luck)),
            note: luckNote,
          ),
        ),
    ];
  }

  /// The bits gained guess by guess, up to the one on show.
  Widget _bits(ColorScheme c, GuessMetrics m) {
    final steps = [
      for (var i = 0; i < r.guesses.length; i++)
        WaterfallStep(
          r.guesses[i],
          // (no luck: the whole bar is what the guess got)
          r.luckless ? metric(i).gain : metric(i).expectedGain,
          metric(i).gain,
          landscapes[i]?.bestGain,
        ),
    ];
    final far = [for (var i = 0; i <= step; i++) metric(i).gain]
        .fold<double>(0, (a, b) => a + b);
    final lucky = m.gain - m.expectedGain;
    String f2(double v) => v.toStringAsFixed(2);
    String sg(double v) => v < 0 ? '−${f2(-v)}' : '+${f2(v)}';
    final dim = c.onSurface.withValues(alpha: dimAlpha);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MeasureBlock(
          title: tr.reviewBitsGained,
          which: 'bits',
          tip: _tips['bits']!,
          lead: [
            Text(
              tr.reviewBitsHalves,
              style: TextStyle(fontSize: captionSize, height: 1.4, color: dim),
            ),
            const SizedBox(height: 4),
            // (an equation's signs as its tiles show them)
            Caption(
              tr.reviewBitsGuess(
                step + 1,
                r.guesses[step].split('').map(faceOf).join(),
              ),
            ),
            const SizedBox(height: 6),
          ],
          rows: [
            (tr.reviewBitsExpected, f2(m.expectedGain)),
            if (!r.luckless) (tr.gameLuck, sg(lucky)),
          ],
          result: (
            r.theirName == null
                ? tr.reviewBitsGot
                : tr.reviewBitsGotTheirs(r.theirName!),
            tr.reviewBitsValue(f2(m.gain)),
          ),
          after: [
            measureLine(
              c,
              tr.reviewBitsTotal,
              tr.reviewBitsOfNeeded(f2(far), f2(_needed)),
            ),
            const SizedBox(height: 8),
            BitsLegend(theirName: r.theirName, showLuck: !r.luckless),
            const SizedBox(height: 8),
            Text(
              tr.reviewBarsStart,
              style: TextStyle(fontSize: captionSize, height: 1.4, color: dim),
            ),
          ],
        ),
        const SizedBox(height: 6),
        BitsWaterfall(steps: steps, needed: _needed, current: step),
      ],
    );
  }

  /// How common the words still possible were, most common first, with your
  /// guess and the answer marked where they stand.
  Widget _frequency(ColorScheme c) {
    final words = r.befores[step];
    if (words.isEmpty) return const SizedBox();
    final series = frequencySeries(words, _weight, _weight.values);
    final guessAt = words.indexOf(r.guesses[step]);
    final answerAt = words.indexOf(r.answer);
    final dim = TextStyle(
      fontSize: captionSize,
      color: c.onSurface.withValues(alpha: dimAlpha),
    );
    Widget key(Color color, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, color: color),
        const SizedBox(width: 6),
        Flexible(child: Text(label, style: dim)),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Caption(tr.reviewByHowCommon(words.length)),
        const SizedBox(height: 8),
        _FrequencyPlot(
          words: words,
          series: series,
          guessAt: guessAt,
          answerAt: answerAt,
          theirName: r.theirName,
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(tr.reviewMostCommon, style: dim),
            Text(tr.reviewRarest, style: dim),
          ],
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 16,
          runSpacing: 2,
          children: [
            if (guessAt >= 0)
              key(
                c.primary,
                r.theirName == null
                    ? tr.reviewLegendGuess
                    : tr.reviewLegendGuessTheirs(r.theirName!),
              ),
            if (answerAt >= 0) key(c.secondary, tr.reviewLegendAnswer),
          ],
        ),
      ],
    );
  }

  /// Three lists side by side: the best skill, the highest risk and the
  /// luckiest guess for this answer. The last try lists the likeliest words.
  Widget _picks(ColorScheme c, GuessMetrics m, List<Recommendation>? top) {
    final finalTry = _isFinalTry(step);
    final fits = r.befores[step];
    final land = landscapes[step];
    String pct(double v) =>
        v == 0 ? '0%' : (v < 10 ? '${v.toStringAsFixed(1)}%' : '${v.round()}%');

    Widget column(
      String title,
      String which,
      List<(String, String)> rows, {
      String? info,
    }) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: captionSize,
                  letterSpacing: .4,
                  color: metricColor(c, which),
                ),
              ),
            ),
            if (info != null) ...[
              const SizedBox(width: 4),
              InfoDot(info, title: title),
            ],
          ],
        ),
        Divider(color: c.outlineVariant),
        if (rows.isEmpty)
          const Caption('…')
        else
          for (final (w, v) in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      w,
                      key: ValueKey('$which-word-$w'),
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                  SizedBox(
                    width: 40,
                    child: Text(
                      v,
                      key: ValueKey('$which-value-$w'),
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 13,
                        color: metricColor(c, which),
                      ),
                    ),
                  ),
                ],
              ),
            ),
      ],
    );

    if (finalTry) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          column(tr.reviewLikeliest, 'skill', [
            if (top != null)
              for (final p in top) (p.word, pct(p.skill)),
          ]),
          Text(
            r.weights != null
                ? tr.reviewByHowLikely(fits.length)
                : tr.reviewEquallyLikely(fits.length),
            key: const ValueKey('pick-each'),
            style: TextStyle(
              fontSize: captionSize,
              color: c.onSurface.withValues(alpha: dimAlpha),
            ),
          ),
        ],
      );
    }
    final best = land?.bestRisk ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: column(tr.reviewBestSkill, 'skill', [
                if (top != null)
                  for (final p in top) (p.word, '${p.skill.round()}'),
              ]),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: column(tr.reviewTopRisk, 'risk', [
                if (land != null)
                  for (final p in land.riskiest)
                    (
                      p.word,
                      best <= 0 ? '0' : '${(p.raw / best * 100).round()}',
                    ),
              ]),
            ),
            if (!r.luckless) ...[
              const SizedBox(width: 12),
              Expanded(
                child: column(tr.reviewLuckiest, 'luck', [
                  if (land != null)
                    for (final p in land.luckiest) (p.word, signedLuck(p.luck)),
                ]),
              ),
            ],
          ],
        ),
        reviewLink(WikiPage.solverAndLearn, label: tr.reviewHowPicks),
      ],
    );
  }
}

/// The heights of the plot for [words] (most common first): each word's
/// log-weight scaled to 0..1 between the rarest and the most common word of
/// [all], the weights of the whole pool, so that every step shares one scale.
/// A word missing from [weights] counts as the rarest.
List<double> frequencySeries(
  List<String> words,
  Map<String, int> weights,
  Iterable<int> all,
) {
  double lg(int w) => log(max(w, 1)) / ln10;
  final lo = all.isEmpty ? 0.0 : all.map(lg).reduce(min);
  final hi = all.isEmpty ? 1.0 : all.map(lg).reduce(max);
  final span = hi - lo;
  return [
    for (final w in words)
      span <= 0
          ? 1.0
          : ((lg(weights[w] ?? 1) - lo) / span).clamp(0.0, 1.0).toDouble(),
  ];
}

class _FrequencyPainter extends CustomPainter {
  _FrequencyPainter(
    this.series, {
    required this.bars,
    required this.guessAt,
    required this.answerAt,
    required this.base,
    required this.guess,
    required this.answer,
    required this.axis,
    required this.hoverColor,
    this.hover = -1,
  });
  final List<double> series;
  final bool bars;
  final int guessAt, answerAt;
  final Color base, guess, answer, axis, hoverColor;

  /// The word the pointer is on, or -1.
  final int hover;

  @override
  void paint(Canvas canvas, Size size) {
    final n = series.length;
    if (n == 0) return;
    // a floor, so the rarest word still shows as a sliver
    double h(double v) => (0.06 + 0.94 * v) * size.height;
    canvas.drawLine(
      Offset(0, size.height),
      Offset(size.width, size.height),
      Paint()
        ..color = axis
        ..strokeWidth = 1,
    );
    Color colorOf(int i) => i == answerAt
        ? answer
        : i == guessAt
        ? guess
        : base;
    if (bars) {
      final slot = size.width / n;
      final w = max(1.0, slot * .7);
      for (var i = 0; i < n; i++) {
        final x = slot * i + (slot - w) / 2;
        canvas.drawRect(
          Rect.fromLTWH(x, size.height - h(series[i]), w, h(series[i])),
          Paint()..color = i == hover ? hoverColor : colorOf(i),
        );
      }
      return;
    }
    // many words: an area, one column per pixel pair, the marks as lines
    final cols = max(2, (size.width / 2).floor());
    final path = Path()..moveTo(0, size.height);
    for (var k = 0; k < cols; k++) {
      final i = (k / (cols - 1) * (n - 1)).round();
      path.lineTo(k / (cols - 1) * size.width, size.height - h(series[i]));
    }
    path
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = base);
    for (final i in [guessAt, answerAt, hover]) {
      if (i < 0) continue;
      final x = n == 1 ? 0.0 : i / (n - 1) * size.width;
      canvas.drawLine(
        Offset(x, size.height - h(series[i])),
        Offset(x, size.height),
        Paint()
          ..color = i == hover ? hoverColor : colorOf(i)
          ..strokeWidth = 2,
      );
      canvas.drawCircle(
        Offset(x, size.height - h(series[i])),
        3,
        Paint()..color = i == hover ? hoverColor : colorOf(i),
      );
    }
  }

  @override
  bool shouldRepaint(_FrequencyPainter old) =>
      old.series != series ||
      old.guessAt != guessAt ||
      old.answerAt != answerAt ||
      old.hover != hover ||
      old.hoverColor != hoverColor ||
      old.bars != bars;
}

/// The plot of the words still possible, by how common, that tells the word
/// under the pointer: hover with a mouse, or touch and drag along it. The word
/// is lit in the plot and named in a tooltip above it.
class _FrequencyPlot extends StatefulWidget {
  const _FrequencyPlot({
    required this.words,
    required this.series,
    required this.guessAt,
    required this.answerAt,
    this.theirName,
  });

  /// The words, most common first, and the height of each in the plot.
  final List<String> words;
  final List<double> series;
  final int guessAt, answerAt;

  /// The friend whose guess this is, when it is not the player's own.
  final String? theirName;

  @override
  State<_FrequencyPlot> createState() => _FrequencyPlotState();
}

class _FrequencyPlotState extends State<_FrequencyPlot> {
  int _hover = -1;
  Timer? _fade;

  @override
  void didUpdateWidget(_FrequencyPlot old) {
    super.didUpdateWidget(old);
    if (old.words != widget.words) _hover = -1;
  }

  @override
  void dispose() {
    _fade?.cancel();
    super.dispose();
  }

  bool get _bars => widget.words.length <= 60;

  /// The word at [dx] in a plot [width] wide, as the painter lays them out.
  int _at(double dx, double width) {
    final n = widget.words.length;
    if (n == 0 || width <= 0) return -1;
    if (_bars) return (dx / (width / n)).floor().clamp(0, n - 1);
    return n == 1 ? 0 : (dx / width * (n - 1)).round().clamp(0, n - 1);
  }

  void _point(Offset local, double width) {
    _fade?.cancel();
    final i = _at(local.dx, width);
    if (i != _hover) setState(() => _hover = i);
  }

  /// A mouse leaves at once; a finger lifted leaves the word named a moment.
  void _leave({bool soon = false}) {
    _fade?.cancel();
    if (soon) {
      _fade = Timer(const Duration(milliseconds: 1400), () {
        if (mounted) setState(() => _hover = -1);
      });
    } else if (_hover != -1) {
      setState(() => _hover = -1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final n = widget.words.length;
    return SizedBox(
      height: 72,
      width: double.infinity,
      child: LayoutBuilder(
        builder: (context, box) {
          final width = box.maxWidth;
          // where the lit word stands, to put the tooltip over it
          double xOf(int i) => _bars
              ? (i + .5) * width / n
              : (n == 1 ? 0.0 : i / (n - 1) * width);
          final i = _hover;
          return MouseRegion(
            onHover: (e) => _point(e.localPosition, width),
            onExit: (_) => _leave(),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _point(d.localPosition, width),
              onTapUp: (_) => _leave(soon: true),
              onTapCancel: () => _leave(soon: true),
              onHorizontalDragStart: (d) => _point(d.localPosition, width),
              onHorizontalDragUpdate: (d) => _point(d.localPosition, width),
              onHorizontalDragEnd: (_) => _leave(soon: true),
              onHorizontalDragCancel: () => _leave(soon: true),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      key: const ValueKey('freq-plot'),
                      painter: _FrequencyPainter(
                        widget.series,
                        bars: _bars,
                        guessAt: widget.guessAt,
                        answerAt: widget.answerAt,
                        hover: i,
                        base: c.onSurface.withValues(alpha: .3),
                        guess: c.primary,
                        answer: c.secondary,
                        axis: c.outlineVariant,
                        hoverColor: c.onSurface,
                      ),
                    ),
                  ),
                  if (i >= 0 && i < n)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: -30,
                      child: IgnorePointer(
                        // over the word, held inside the plot at either end
                        child: Align(
                          alignment: Alignment(
                            (xOf(i) / width * 2 - 1).clamp(-1.0, 1.0),
                            0,
                          ),
                          child: Container(
                            key: const ValueKey('freq-tooltip'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: c.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: Text(
                              i == widget.answerAt
                                  ? tr.reviewTipAnswer(widget.words[i])
                                  : i == widget.guessAt
                                  ? widget.theirName == null
                                        ? tr.reviewTipGuess(widget.words[i])
                                        : tr.reviewTipGuessTheirs(
                                            widget.words[i],
                                            widget.theirName!,
                                          )
                                  : widget.words[i],
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: captionSize,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
