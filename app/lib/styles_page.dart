import 'dart:math';

import 'package:flutter/material.dart';

import 'learn_styles.dart';
import 'logic.dart' hide freshLetters;
import 'main.dart';
import 'playstyle.dart';
import 'styles_lesson.dart';
import 'settings_button.dart';
import 'ui.dart';
import 'words.dart';
import 'l10n/tr.dart';
import 'learn_text.dart' show countOf, thingKey;

/// The styles, as a lesson: the three habits of the opening and the two of the
/// end that a playstyle is made of, each with the rule that counts a guess as it,
/// when it is the right one to play, and a real example worked out for your
/// language and length. Luck is explained at the end, not taught: it is what the
/// answer did, and it averages nothing. Nothing here is scored.
class StylesPage extends StatefulWidget {
  const StylesPage({super.key, required this.bank});
  final WordBank bank;

  @override
  State<StylesPage> createState() => _StylesPageState();
}

/// When each habit is the right one to play, in a line or two.
String whenRight(Behaviour b) => switch (b) {
  Behaviour.maximiser => tr.learnWhenMaximiser,
  Behaviour.eliminator => tr.learnWhenEliminator,
  Behaviour.gambler => tr.learnWhenGambler,
  Behaviour.closer => tr.learnWhenCloser,
  Behaviour.prober => tr.learnWhenProber,
};

class _StylesPageState extends State<StylesPage> {
  late final int length = appState.learnLength;
  late final List<String> _all = widget.bank.guessable(length);
  late final Map<String, int>? _law = widget.bank.law(
    length,
    appState.learnDraw,
  );

  OpeningPosition? position;
  List<OpeningExample> openings = const [];
  LuckSpread? luck;
  final closings = <Behaviour, ClosingExample>{};
  bool closingDone = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final pos = await openingPosition(
      bank: widget.bank,
      length: length,
      draw: appState.learnDraw,
    );
    if (!mounted) return;
    final ex = openingExamples(pos: pos, guessable: _all, weights: _law);
    final gambler = ex.firstWhere((e) => e.behaviour == Behaviour.gambler);
    setState(() {
      position = pos;
      openings = ex;
      luck = luckSpread(pos.eligible, gambler.word, _law);
    });
    await closingExamples(
      bank: widget.bank,
      length: length,
      draw: appState.learnDraw,
      onFound: (e) {
        if (mounted) setState(() => closings[e.behaviour] = e);
      },
    );
    if (mounted) setState(() => closingDone = true);
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final lang = widget.bank.language.name.toLowerCase();
    final dim = TextStyle(
      fontSize: captionSize,
      color: c.onSurface.withValues(alpha: dimAlpha),
    );
    return Scaffold(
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
                tr.learnStylesHead(lang, length),
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, letterSpacing: 1.5),
              ),
            ),
          ],
        ),
        actions: [const SettingsButton()],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(19, 4, 19, 28),
              children: [
                Caption(tr.learnStylesIntro),
                const SizedBox(height: 16),
                Caption(
                  tr.learnStylesOpening(
                    thingKey(appState.learnMode),
                    earlyFrom,
                  ),
                ),
                const SizedBox(height: 8),
                for (final b in [
                  Behaviour.maximiser,
                  Behaviour.eliminator,
                  Behaviour.gambler,
                ])
                  _card(c, dim, b, _openingBody(c, dim, b)),
                const SizedBox(height: 10),
                Caption(
                  tr.learnStylesEnd(
                    thingKey(appState.learnMode),
                    endUpTo,
                    endGreens,
                  ),
                ),
                const SizedBox(height: 8),
                for (final b in [Behaviour.closer, Behaviour.prober])
                  _card(c, dim, b, _closingBody(c, dim, b)),
                const SizedBox(height: 10),
                Caption(tr.learnBetweenThem),
                const SizedBox(height: 6),
                Text(
                  tr.learnStylesMiddle(
                    thingKey(appState.learnMode),
                    endUpTo,
                    earlyFrom - 1,
                    endGreens,
                  ),
                  style: dim,
                ),
                const SizedBox(height: 18),
                const Divider(),
                const SizedBox(height: 10),
                _luck(c, dim),
                const SizedBox(height: 18),
                const Divider(),
                const SizedBox(height: 10),
                _grid(c, dim),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(ColorScheme c, TextStyle dim, Behaviour b, Widget body) {
    return Padding(
      key: ValueKey('style-card-${b.label}'),
      padding: const EdgeInsets.only(bottom: 14),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        decoration: BoxDecoration(
          color: c.surfaceContainerHighest,
          border: Border.fromBorderSide(hairline(c)),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                TablerIcon(b.icon, size: 22, color: c.primary),
                const SizedBox(width: 8),
                Text(
                  b.title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(b.what),
            const SizedBox(height: 2),
            Text(tr.learnCountedWhen(b.rule), style: dim),
            const SizedBox(height: 8),
            Text(whenRight(b), key: ValueKey('style-when-${b.label}')),
            const SizedBox(height: 10),
            body,
          ],
        ),
      ),
    );
  }

  Widget _openingBody(ColorScheme c, TextStyle dim, Behaviour b) {
    final pos = position;
    if (pos == null) {
      return Text(tr.learnExampleWorking, style: dim);
    }
    final e = openings.firstWhere((x) => x.behaviour == b);
    final p = e.profile;
    final top = e.walk.groups.map((g) => g.words.length).reduce(max);
    return Column(
      key: ValueKey('style-example-${b.label}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          pos.marks.isEmpty
              ? tr.learnExampleStart
              : tr.learnExampleAfter(
                  thingKey(appState.learnMode),
                  pos.first,
                  pos.eligible.length,
                ),
          style: dim,
        ),
        if (pos.marks.isNotEmpty) ...[
          const SizedBox(height: 4),
          _tiles(pos.first, pos.marks, 18),
        ],
        const SizedBox(height: 6),
        Text(
          e.word,
          style: TextStyle(
            fontSize: 22,
            letterSpacing: 3,
            fontWeight: FontWeight.bold,
            color: c.primary,
          ),
        ),
        Text(
          tr.learnExampleNumbers(
            p.skill.round(),
            '${p.risk?.round() ?? '–'}',
            '${p.rank?.round() ?? '–'}',
            p.fresh,
          ),
          key: ValueKey('style-numbers-${b.label}'),
        ),
        Text(
          tr.learnExampleSplit(
            thingKey(appState.learnMode),
            e.walk.groups.length,
            e.walk.expectedLeft.toStringAsFixed(1),
            e.walk.words,
            top,
          ),
          style: dim,
        ),
        if (b == Behaviour.eliminator && e.qualifies)
          Text(tr.learnGivesUp((100 - p.skill).round()), style: dim),
        const SizedBox(height: 4),
        Text(styleLine(p), style: dim),
        if (!e.qualifies)
          Text(
            tr.learnNoneQualifies(b.title),
            style: TextStyle(fontSize: captionSize, color: c.error),
          ),
      ],
    );
  }

  Widget _closingBody(ColorScheme c, TextStyle dim, Behaviour b) {
    final e = closings[b];
    if (e == null) {
      return Text(
        closingDone ? tr.learnNoExample : tr.learnExampleLooking,
        style: dim,
      );
    }
    final q = e.question;
    final best = e.best;
    final other = e.other;
    final fits = q.eligible.length;
    return Column(
      key: ValueKey('style-example-${b.label}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr.learnExampleClosing(
            thingKey(appState.learnMode),
            fits,
            q.triesLeft ?? 1,
          ),
          style: dim,
        ),
        const SizedBox(height: 4),
        for (var g = 0; g < q.guesses.length; g++)
          _tiles(q.guesses[g], q.marks[g], 18),
        const SizedBox(height: 6),
        for (final o in [
          ...q.options,
        ]..sort((a, b) => (b.win ?? 0).compareTo(a.win ?? 0)))
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text(
              '${tr.learnExampleOption(o.word, q.eligible.contains(o.word) ? 'yes' : 'no', ((o.win ?? 0) * 100).round())}'
              '${identical(o, best) ? '  ${tr.learnTheBestMark}' : ''}',
              style: identical(o, best)
                  ? TextStyle(color: c.primary, fontWeight: FontWeight.bold)
                  : null,
            ),
          ),
        const SizedBox(height: 4),
        for (final line in q.closingLines(best)) Text(line, style: dim),
        if (other != null)
          Text(
            b == Behaviour.closer
                ? tr.learnProbeOnly(
                    other.word,
                    ((other.win ?? 0) * 100).round(),
                  )
                : tr.learnFitOnly(other.word, ((other.win ?? 0) * 100).round()),
            style: dim,
          ),
      ],
    );
  }

  Widget _tiles(String word, List<Mark> marks, double size) => Padding(
    padding: const EdgeInsets.only(bottom: 3),
    child: Row(
      children: [
        for (var i = 0; i < word.length; i++)
          Padding(
            padding: const EdgeInsets.only(right: 3),
            child: MarkTile(word[i], mark: marks[i], size: size),
          ),
      ],
    ),
  );

  Widget _luck(ColorScheme c, TextStyle dim) {
    final l = luck;
    return Column(
      key: const ValueKey('style-luck'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Caption(tr.learnLuckCaption),
        const SizedBox(height: 8),
        Text(tr.learnLuckExplained(thingKey(appState.learnMode))),
        const SizedBox(height: 10),
        if (l == null)
          Text(tr.learnExampleWorking, style: dim)
        else ...[
          Text(tr.learnLuckGuessBy(l.guess), style: dim),
          const SizedBox(height: 4),
          for (final r in _picked(l.rows))
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                tr.learnLuckRow(
                  countOf(appState.learnMode, r.group.words.length),
                  (r.group.chance * 100).toStringAsFixed(1),
                  '${r.luck >= 0 ? '+' : '−'}${r.luck.abs().round()}',
                ),
              ),
            ),
          const SizedBox(height: 4),
          Text(
            tr.learnLuckMean(
              l.mean.abs() < 0.05 ? '0' : l.mean.toStringAsFixed(1),
            ),
            key: const ValueKey('style-luck-mean'),
            style: dim,
          ),
        ],
      ],
    );
  }

  /// A handful of the groups, the biggest to the smallest: the two biggest, one
  /// from the middle, the two smallest.
  List<LuckRow> _picked(List<LuckRow> rows) {
    final n = rows.length;
    final at = {
      0,
      1,
      n ~/ 2,
      n - 2,
      n - 1,
    }.where((i) => i >= 0 && i < n).toList()..sort();
    return [for (final i in at) rows[i]];
  }

  Widget _grid(ColorScheme c, TextStyle dim) {
    const early = [
      Behaviour.maximiser,
      Behaviour.eliminator,
      Behaviour.gambler,
    ];
    const end = [Behaviour.closer, Behaviour.prober];
    return Column(
      key: const ValueKey('style-grid'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Caption(tr.learnPairStyle),
        const SizedBox(height: 8),
        for (final e in early)
          for (final d in end)
            Padding(
              key: ValueKey('style-grid-${styleOf(e, d).id}'),
              padding: const EdgeInsets.only(bottom: 4),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: styleOf(e, d).name,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: c.primary,
                      ),
                    ),
                    TextSpan(text: '  ${e.title} + ${d.title}', style: dim),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}
