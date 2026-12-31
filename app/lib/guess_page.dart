import 'dart:math';

import 'package:flutter/material.dart';

import 'app_log.dart';
import 'calc_dialog.dart';
import 'learn_log.dart';
import 'celebration.dart';
import 'guess_quiz.dart';
import 'l10n/tr.dart';
import 'logic.dart';
import 'main.dart';
import 'typing_keys.dart';
import 'tonal.dart';
import 'ui.dart';
import 'ui_kit.dart';
import 'words.dart';

/// Guess the best, an endless quiz of real positions. The questions alternate
/// between two kinds: which guess splits the rest best (skill), and which of
/// four guesses, all played against the same hidden word, got the luckiest
/// reply (luck). Not scored and not kept, as learn is not.
class GuessPage extends StatefulWidget {
  const GuessPage({super.key, required this.bank, this.seed});
  final WordBank bank;

  /// Fixes the questions drawn, for a test; null draws at random.
  final int? seed;

  @override
  State<GuessPage> createState() => _GuessPageState();
}

class _GuessPageState extends State<GuessPage> {
  late final _rng = Random(widget.seed);
  late final int length = appState.learnLength;
  GuessQuestion? question;
  int? picked;
  bool failed = false;
  int _count = 0;
  int _asked = 0;
  int _right = 0;
  double _skill = 0;

  @override
  void initState() {
    super.initState();
    _next();
  }

  /// Works out the next question (first skill, then luck, then skill...).
  Future<void> _next() async {
    final kind = _count.isEven ? GuessKind.skill : GuessKind.luck;
    _count++;
    setState(() {
      question = null;
      picked = null;
      failed = false;
    });
    GuessQuestion? q;
    try {
      // let the "finding" caption show before the work
      await Future<void>.delayed(Duration.zero);
      q = buildGuessQuestion(
        bank: widget.bank,
        length: length,
        draw: appState.learnDraw,
        rng: _rng,
        kind: kind,
      );
    } catch (e) {
      appLog.w('learn', 'could not build a guess question ${e.runtimeType}');
    }
    if (!mounted) return;
    setState(() {
      question = q;
      failed = q == null;
    });
  }

  void _pick(int i) {
    if (question == null || picked != null) return;
    setState(() => picked = i);
    _count10(i);
  }

  /// Ten questions are a round of the learn record: how many were right, and the
  /// mean skill of the words picked. Leaving before the tenth keeps nothing.
  void _count10(int i) {
    try {
      final q = question!;
      _asked++;
      if (i == q.rightIndex) _right++;
      _skill += q.options[i].skill;
      if (_asked < drillRoundLength) return;
      final earned = appState.recordLearn(
        LearnEvent(
          kind: LearnKind.choose,
          language: widget.bank.language.code,
          length: length,
          date: DateTime.now().toIso8601String().substring(0, 10),
          questions: _asked,
          right: _right,
          avgSkill: _skill / _asked,
          mode: appState.learnMode,
        ),
      );
      _asked = 0;
      _right = 0;
      _skill = 0;
      if (earned.isNotEmpty) {
        showMedalToast(context, earned, lexPaid(earned, appState.lex.lastPaid));
      }
    } catch (e) {
      appLog.w('learn', 'could not record a round: ${e.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final lang = widget.bank.language.name.toLowerCase();
    return Focus(
      autofocus: true,
      onKeyEvent: (_, e) => handleChoiceKey(
        e,
        count: question?.options.length ?? 0,
        answered: picked != null,
        pick: _pick,
        next: _next,
      ),
      child: Scaffold(
        appBar: AppBar(
          title: LearnTitle(
            tr.gameGuessTitle(lang, length),
            flag: widget.bank.language.flag,
          ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      pageMargin,
                      pageTopGap,
                      pageMargin,
                      0,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: _body(context, c),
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

  CalcSpec _questionSpec(GuessQuestion q) {
    final n = q.eligible.length;
    return q.kind == GuessKind.skill
        ? CalcSpec(
            metric: 'skill',
            title: tr.gameSplitTitle,
            intro: tr.gameSplitIntro,
            rows: [
              (tr.gameWordsThatFit, '$n'),
              (tr.gameBitsToFind, bitsOf(1 / n).toStringAsFixed(2)),
            ],
            note: tr.gameSplitNote,
          )
        : CalcSpec(
            metric: 'luck',
            title: tr.gameLuckiestTitle,
            intro: tr.gameLuckiestIntro,
            rows: [(tr.gameWordsThatFit, '$n')],
            note: tr.gameLuckNote,
          );
  }

  CalcSpec _optionSpec(GuessQuestion q, GuessOption o) {
    final n = q.eligible.length;
    final plot = q.plotOf(o);
    if (q.kind == GuessKind.skill) {
      return CalcSpec(
        metric: 'skill',
        title: o.word,
        intro: tr.gameSplitsInto(o.word, n, o.groups),
        rows: [
          (tr.gameGroups, '${o.groups}'),
          (tr.gameBitsGained, o.h.toStringAsFixed(2)),
          (tr.gameBestH, q.bestH.toStringAsFixed(2)),
          (tr.gameBiggestGroup, '${o.largest}'),
        ],
        result: (tr.gameSkillFormula, '${o.skill.round()}'),
        plot: plot,
      );
    }
    return CalcSpec(
      metric: 'luck',
      title: o.word,
      intro: tr.gameLuckIntro(q.answer, o.word, o.landedWords, n),
      rows: [
        (tr.gameGroup, '${o.landedWords}'),
        (tr.gameBitsOfReply, o.bits.toStringAsFixed(2)),
        (tr.gameAverageGain, o.h.toStringAsFixed(2)),
      ],
      result: (tr.gameLuckFormula, luckText(o.luck)),
      plot: plot,
    );
  }

  /// The words expected to be left after [o]: the words that fit over 2 to the
  /// power of the bits it gains, as the calculation says.
  int _leftOf(GuessQuestion q, GuessOption o) =>
      max(1, (q.eligible.length / pow(2, o.h)).round());

  int _maxLeftOf(GuessQuestion q) =>
      q.options.fold<int>(1, (m, o) => max(m, _leftOf(q, o)));

  /// A bar of [f] (0 to 1) of the width, on the tone three above the page.
  Widget _bar(BuildContext context, ColorScheme c, double f) {
    final v = f > 1 ? 1.0 : (f < 0 ? 0.0 : f);
    return Container(
      height: 6,
      decoration: BoxDecoration(
        color: tonesOf(context).s3,
        borderRadius: BorderRadius.circular(3),
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: v,
          child: Container(
            height: 6,
            decoration: BoxDecoration(
              color: c.primary,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _body(BuildContext context, ColorScheme c) {
    final dim = TextStyle(
      fontSize: captionSize,
      color: c.onSurface.withValues(alpha: dimAlpha),
    );
    if (failed) {
      return [Caption(tr.gameNoPosition)];
    }
    final q = question;
    if (q == null) return [Caption(tr.gameFindingPosition)];
    final p = picked;
    final skill = q.kind == GuessKind.skill;
    // the words around the bold one
    final after = tr.gameAfterYouGot('\u0000').split('\u0000');
    final n = q.eligible.length;
    return [
      TonalCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: after.first),
                  TextSpan(
                    text: q.first,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  TextSpan(text: after.last),
                ],
              ),
              style: dim,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                for (var i = 0; i < length; i++) ...[
                  if (i > 0) const SizedBox(width: 4),
                  MarkSquare(q.marks[i], size: 18, radius: 4),
                ],
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    skill ? tr.gameAskSkill(n) : tr.gameAskLuck(n),
                    key: const ValueKey('guess-question'),
                    style: const TextStyle(fontSize: 14),
                  ),
                ),
                const SizedBox(width: 8),
                CalcDot(_questionSpec(q)),
              ],
            ),
            if (!skill) ...[
              const SizedBox(height: 4),
              Text(tr.gameAllFourPlayed, style: dim),
            ],
          ],
        ),
      ),
      SectionLabel(p == null ? tr.gamePickOne : tr.gameWordsLeftAfter),
      for (var i = 0; i < q.options.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _option(context, c, q, i),
        ),
      if (p != null) ...[
        const SizedBox(height: 4),
        _verdict(c, q, p),
        const SizedBox(height: 12),
        FilledButton(
          key: const ValueKey('guess-next'),
          onPressed: _next,
          child: Text(tr.gameNext),
        ),
      ],
    ];
  }

  Widget _option(BuildContext context, ColorScheme c, GuessQuestion q, int i) {
    final o = q.options[i];
    final p = picked;
    final tones = tonesOf(context);
    final skill = q.kind == GuessKind.skill;
    final isRight = p != null && i == q.rightIndex;
    final isPicked = p != null && i == p;
    final fill = isRight
        ? c.secondaryContainer
        : isPicked
        ? tones.s2
        : tones.s1;
    final ink = isRight ? c.onSecondaryContainer : c.onSurface;
    final tileFill = isPicked && !isRight ? tones.s3 : tones.s2;
    final left = _leftOf(q, o);
    final colour = metricColor(c, skill ? 'skill' : 'luck');
    final numbers = skill
        ? '${o.h.toStringAsFixed(2)} bits · ${tr.gameGroupCount(o.groups)} · '
              '${tr.gameSkillValue('${o.skill.round()}')}'
        : '${tr.gameLuckValue(luckText(o.luck))} · ${tr.gameGroupOf(o.landedWords)} · '
              '${o.bits.toStringAsFixed(2)} bits';
    return Material(
      key: ValueKey('guess-option-$i'),
      color: fill,
      borderRadius: BorderRadius.circular(radiusContainer),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: p == null ? () => _pick(i) : null,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var k = 0; k < o.word.length; k++) ...[
                        if (k > 0) const SizedBox(width: 6),
                        Container(
                          width: 32,
                          height: 32,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: tileFill,
                            borderRadius: BorderRadius.circular(radiusElement),
                          ),
                          child: Text(
                            o.word[k],
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: ink,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const Spacer(),
                  if (p == null)
                    Icon(
                      Icons.chevron_right,
                      size: 20,
                      color: c.onSurfaceVariant,
                    )
                  else
                    Text(
                      '$left',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: ink,
                      ),
                    ),
                ],
              ),
              if (p != null) ...[
                const SizedBox(height: 10),
                _bar(context, c, left / _maxLeftOf(q)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        numbers,
                        style: TextStyle(
                          fontSize: captionSize,
                          fontWeight: isRight ? FontWeight.bold : null,
                          color: isRight ? ink : colour,
                        ),
                      ),
                    ),
                    CalcDot(_optionSpec(q, o)),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _verdict(ColorScheme c, GuessQuestion q, int p) {
    final right = p == q.rightIndex;
    return Column(
      key: const ValueKey('guess-verdict'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          right ? tr.gameRight : tr.gameNotThisOne(q.right.word),
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: right ? c.secondary : c.error,
          ),
        ),
        if (q.kind == GuessKind.luck)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              tr.gameTheWordWasStop(q.answer),
              style: TextStyle(
                fontSize: captionSize,
                color: c.onSurface.withValues(alpha: dimAlpha),
              ),
            ),
          ),
      ],
    );
  }
}
