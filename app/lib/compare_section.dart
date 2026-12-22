import 'dart:math';

import 'package:flutter/material.dart';

import 'app_log.dart';
import 'daily.dart';
import 'history.dart';
import 'logic.dart';
import 'modes.dart';
import 'profile_sheet.dart';
import 'replay.dart';
import 'share_link.dart';
import 'ui.dart';
import 'words.dart';

/// "how you compare" on the end sheet of a game that was sent by link: one line
/// per measure, with "you" and a circle for each sender of the game.

/// The numbers of one player: the guesses made, whether the game was solved, and
/// the scores. A score that is null is not there; [pending] says the skill and
/// risk are still being worked out.
class CompareNumbers {
  const CompareNumbers({
    required this.guesses,
    required this.solved,
    this.skill,
    this.luck,
    this.risk,
    this.pending = false,
  });
  final int guesses;
  final bool solved;
  final double? skill, luck, risk;
  final bool pending;

  /// The try the game ended on; an unsolved one counts as one more than the
  /// [limit] (0: an endless game).
  int tries(int limit) => solved || limit <= 0 ? guesses : limit + 1;
}

/// The guess rows of bare words.
List<GuessRow> _rowsOf(List<String> words) => [
  for (final (i, w) in words.indexed) GuessRow(game: 0, n: i, word: w),
];

GameRow _rowWithAnswer(GameRow g, String answer) => GameRow(
  id: g.id,
  at: g.at,
  lang: g.lang,
  mode: g.mode,
  length: g.length,
  tries: g.tries,
  pool: g.pool,
  answers: [answer],
  won: g.won,
  daily: g.daily,
  draw: g.draw,
  largest: g.largest,
);

/// The word a mastermind settled on for [guesses]: its replies are worked out
/// again as the game gave them (see game.dart). Null when they cannot be (a free
/// mastermind draws its replies at random).
String? _mastermindAnswer(WordBank bank, GameRow g, List<String> guesses) {
  if (!g.largest && g.daily.isEmpty) return null;
  var eligible = lawOfGame(bank, g).eligible;
  final plain = bank.language.code == 'en';
  for (final (i, word) in guesses.indexed) {
    final m = g.largest
        ? mastermindLargest(eligible, word)
        : mastermindDailyReply(eligible, word, bank.language.code, g.daily, i);
    if (m.every((x) => x == Mark.correct)) {
      return i == guesses.length - 1 ? word : null;
    }
    eligible = filterEligible(eligible, word, m, plain: plain);
  }
  return eligible.firstOrNull;
}

/// The sender's game as far as it can be told without the slow analysis (tries,
/// solved and luck), with what the analysis needs; null when the guesses cannot
/// be replayed in the game [g].
({CompareNumbers numbers, GameRow row})? _replaySender(
  WordBank bank,
  GameRow g,
  List<String> words,
) {
  if (g.tries > 0 && words.length > g.tries) return null;
  if (words.any((w) => w.length != g.length || !bank.valid.contains(w))) {
    return null;
  }
  double mean(Iterable<double> v) => v.reduce((a, b) => a + b) / v.length;
  if (g.mode.multi) {
    final rec = replayMulti(bank, g, _rowsOf(words));
    // guesses past the end of the game are not this game's
    if (rec.guesses.length != words.length || rec.steps.isEmpty) return null;
    return (
      numbers: CompareNumbers(
        guesses: words.length,
        solved: g.answers.every(words.contains),
        luck: mean(rec.steps.map((s) => s.luck)),
        pending: true,
      ),
      row: g,
    );
  }
  var row = g;
  if (g.mode == GameMode.mastermind) {
    final answer = _mastermindAnswer(bank, g, words);
    if (answer == null) return null;
    row = _rowWithAnswer(g, answer);
  }
  final rec = replayClassic(bank, row, _rowsOf(words));
  final end = rec.guesses.indexOf(rec.answer);
  if (end >= 0 && end != words.length - 1) return null;
  return (
    numbers: CompareNumbers(
      guesses: words.length,
      solved: end >= 0,
      luck: g.largest ? null : mean(rec.metrics.map((m) => m.luck)),
      pending: true,
    ),
    row: row,
  );
}

/// The sender's numbers with the skill and risk, analysed off the UI thread.
Future<CompareNumbers> _scoreSender(
  WordBank bank,
  GameRow g,
  List<String> words,
  CompareNumbers base,
  Map<String, Landscape> opening,
) async {
  final rows = g.mode.multi
      ? await rescoreMulti(bank, g, _rowsOf(words))
      : await rescoreClassic(bank, g, _rowsOf(words), opening: opening);
  // as gameTraits: a guess with one word left is not a gamble
  final risks = [
    for (final r in rows)
      if (r.before > 1 && r.risk != null) r.risk!,
  ];
  return CompareNumbers(
    guesses: base.guesses,
    solved: base.solved,
    skill: rows.map((r) => r.skill).reduce((a, b) => a + b) / rows.length,
    luck: base.luck,
    risk: risks.isEmpty ? null : risks.reduce((a, b) => a + b) / risks.length,
  );
}

class _Sender {
  _Sender(this.sender, this.label);
  final LinkSender sender;

  /// The name, told apart from another of the same name.
  final String label;

  /// Null until the guesses have been replayed.
  CompareNumbers? numbers;
}

class CompareSection extends StatefulWidget {
  const CompareSection({
    super.key,
    required this.bank,
    required this.game,
    required this.senders,
    required this.mine,
    required this.measures,
  });
  final WordBank bank;

  /// The player's game: what the senders' guesses are replayed in.
  final GameRow game;
  final List<LinkSender> senders;
  final CompareNumbers mine;

  /// Whether skill, luck and risk are shown; otherwise the tries alone.
  final bool measures;

  @override
  State<CompareSection> createState() => _CompareSectionState();
}

class _CompareSectionState extends State<CompareSection> {
  late final List<_Sender> _senders;

  /// The senders picked by their pills; none means everyone.
  final _picked = <_Sender>{};

  @override
  void initState() {
    super.initState();
    final all = widget.senders.where((s) => s.guesses.isNotEmpty).toList();
    final names = <String, int>{};
    for (final s in all) {
      names[s.shown] = (names[s.shown] ?? 0) + 1;
    }
    _senders = [
      for (final s in all)
        _Sender(
          s,
          names[s.shown]! > 1 ? '${s.shown} ${s.id.substring(0, 2)}' : s.shown,
        ),
    ];
    WidgetsBinding.instance.addPostFrameCallback((_) => _work());
  }

  Future<void> _work() async {
    final replayed = <_Sender, GameRow>{};
    for (final s in List.of(_senders)) {
      try {
        final r = _replaySender(widget.bank, widget.game, s.sender.guesses);
        if (r != null) {
          s.numbers = r.numbers;
          replayed[s] = r.row;
          continue;
        }
        appLog.w('compare', 'left out a sender: not replayable');
      } catch (e) {
        appLog.w('compare', 'could not replay a sender: ${e.runtimeType}');
      }
      _senders.remove(s);
    }
    if (!mounted) return;
    setState(() {});
    if (!widget.measures) return;
    // the first guess is made in one position for every sender
    final opening = <String, Landscape>{};
    for (final MapEntry(key: s, value: row) in replayed.entries) {
      if (!mounted) return;
      final base = s.numbers!;
      try {
        s.numbers = await _scoreSender(
          widget.bank,
          row,
          s.sender.guesses,
          base,
          opening,
        );
      } catch (e) {
        appLog.w('compare', 'could not score a sender: ${e.runtimeType}');
        // tries and luck stand; no skill or risk
        s.numbers = CompareNumbers(
          guesses: base.guesses,
          solved: base.solved,
          luck: base.luck,
        );
      }
      if (mounted) setState(() {});
    }
  }

  void _pick(_Sender? s) => setState(() {
    if (s == null) {
      _picked.clear();
      return;
    }
    if (!_picked.remove(s)) _picked.add(s);
    if (_picked.length >= _senders.length) _picked.clear();
  });

  @override
  Widget build(BuildContext context) {
    if (_senders.isEmpty) return const SizedBox.shrink();
    final c = Theme.of(context).colorScheme;
    final shown = [
      for (final s in _senders)
        if (_picked.isEmpty || _picked.contains(s)) s,
    ];
    final limit = widget.game.tries;
    final most = limit > 0
        ? limit + 1
        : [
            widget.mine.guesses,
            for (final s in shown) s.numbers?.guesses ?? 0,
          ].fold(2, max);
    final luckShown = [
      ?widget.mine.luck,
      for (final s in shown) ?s.numbers?.luck,
    ];
    final luckSpan = luckShown.any((v) => v.abs() > 50) ? 100.0 : 50.0;
    return Column(
      key: const ValueKey('compare-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Caption('how you compare'),
        const SizedBox(height: 4),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _pill(c, null),
              for (final s in _senders) ...[
                const SizedBox(width: 8),
                _pill(c, s),
              ],
            ],
          ),
        ),
        _measure(
          c,
          shown,
          name: 'tries',
          color: c.onSurface,
          low: 1,
          high: most.toDouble(),
          value: (n) => n.tries(limit).toDouble(),
          fewer: true,
        ),
        if (widget.measures) ...[
          _measure(
            c,
            shown,
            name: 'skill',
            color: metricColor(c, 'skill'),
            low: 0,
            high: 100,
            value: (n) => n.skill,
          ),
          if (!widget.game.largest)
            _measure(
              c,
              shown,
              name: 'luck',
              color: metricColor(c, 'luck'),
              low: -luckSpan,
              high: luckSpan,
              value: (n) => n.luck,
              text: luckText,
            ),
          if (!widget.game.mode.multi)
            _measure(
              c,
              shown,
              name: 'risk',
              color: metricColor(c, 'risk'),
              low: 0,
              high: 100,
              value: (n) => n.risk,
              fewer: true,
              safest: true,
            ),
        ],
        const SizedBox(height: 10),
        const Divider(),
        const SizedBox(height: 10),
      ],
    );
  }

  Widget _pill(ColorScheme c, _Sender? s) {
    final on = s == null ? _picked.isEmpty : _picked.contains(s);
    final hinted = s != null && s.sender.hinted.isNotEmpty;
    return Semantics(
      button: true,
      selected: on,
      label: s == null
          ? 'everyone'
          : '${s.label}${hinted ? ', used a hint' : ''}',
      excludeSemantics: true,
      onTap: () => _pick(s),
      child: InkWell(
        key: ValueKey(
          s == null ? 'compare-everyone' : 'compare-pill-${s.sender.id}',
        ),
        borderRadius: BorderRadius.circular(20),
        onTap: () => _pick(s),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Container(
            constraints: const BoxConstraints(minHeight: 32),
            padding: EdgeInsets.fromLTRB(s == null ? 12 : 6, 2, 12, 2),
            decoration: BoxDecoration(
              color: on ? c.primary.withValues(alpha: .14) : null,
              border: Border.all(color: on ? c.primary : c.outlineVariant),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (s != null) ...[_Avatar(s.sender), const SizedBox(width: 6)],
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 118),
                  child: Text(
                    s?.label ?? 'everyone',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: captionSize),
                  ),
                ),
                if (hinted) ...[
                  const SizedBox(width: 4),
                  Icon(Icons.lightbulb, size: 14, color: c.onSurfaceVariant),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _measure(
    ColorScheme c,
    List<_Sender> shown, {
    required String name,
    required Color color,
    required double low,
    required double high,
    required double? Function(CompareNumbers) value,
    String Function(double)? text,
    bool fewer = false,
    bool safest = false,
  }) {
    final isTries = name == 'tries';
    String say(CompareNumbers n, double v) =>
        isTries && !n.solved ? '✕' : (text ?? (x) => '${x.round()}')(v);
    // the tries are known at once; the luck once the guesses are replayed
    bool pending(CompareNumbers? n) =>
        n == null || (n.pending && (name == 'skill' || name == 'risk'));
    final mine = widget.mine;
    final my = pending(mine) ? null : value(mine);
    final waiting = pending(mine) || shown.any((s) => pending(s.numbers));
    var rank = waiting ? '…' : '';
    if (!waiting && my != null) {
      var better = 0, ranked = 1;
      for (final s in shown) {
        final v = value(s.numbers!);
        if (v == null) continue;
        ranked++;
        // compared as they are read
        if (fewer ? v.round() < my.round() : v.round() > my.round()) better++;
      }
      final place = _ordinal(better + 1);
      rank = safest
          ? (better == 0 ? 'safest' : '$place safest')
          : '$place of $ranked';
    }
    final myText = my != null ? say(mine, my) : (pending(mine) ? '…' : '–');

    String theirs(_Sender s) {
      final n = s.numbers;
      final hint = isTries && s.sender.hinted.isNotEmpty ? ' with a hint' : '';
      if (pending(n)) return '${s.label} still working$hint';
      final v = value(n!);
      final t = v == null
          ? 'none'
          : (isTries && !n.solved ? 'not solved' : say(n, v));
      return '${s.label} $t$hint';
    }

    final said =
        '$name: you ${isTries && !mine.solved ? 'not solved' : myText}, '
        '${shown.map(theirs).join(', ')}'
        '${waiting || rank.isEmpty ? '' : '. you are $rank'}';

    double place(double v) => high <= low
        ? .5
        : ((v - low) / (high - low)).clamp(.04, .96).toDouble();
    final dots = <(LinkSender, double)>[];
    for (final s in shown) {
      final n = s.numbers;
      final v = pending(n) ? null : value(n!);
      if (v == null) continue;
      var at = place(v);
      bool taken(double x) => dots.any((d) => (d.$2 - x).abs() < .059);
      // to the right while it lands on another, or to the left at the end
      final step = at + .06 * dots.where((d) => d.$2 >= at).length > .965
          ? -.06
          : .06;
      while (taken(at) && at + step >= 0 && at + step <= 1) {
        at += step;
      }
      dots.add((s.sender, at));
    }
    const style = TextStyle(fontSize: captionSize);
    return Semantics(
      key: ValueKey('compare-$name'),
      container: true,
      label: said,
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 50),
        child: Row(
          children: [
            SizedBox(
              width: 80,
              child: Text(
                '$name $myText',
                style: style.copyWith(
                  color: color,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SizedBox(
                height: 44,
                child: LayoutBuilder(
                  builder: (context, box) {
                    final w = box.maxWidth;
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 21.5,
                          height: 1,
                          child: ColoredBox(color: c.outlineVariant),
                        ),
                        for (final (s, at) in dots)
                          Positioned(
                            left: at * w - 10,
                            top: 24,
                            child: _Avatar(s),
                          ),
                        if (my != null)
                          Positioned(
                            left: (place(my) * w - 20).clamp(0, max(0, w - 40)),
                            top: 0,
                            width: 40,
                            height: 19,
                            child: Center(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: c.primary,
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  'you',
                                  textScaler: TextScaler.noScaling,
                                  style: style.copyWith(
                                    height: 1.3,
                                    fontWeight: FontWeight.bold,
                                    color: c.onPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 84,
              child: Text(
                // (a long one wraps before "of", not after it)
                rank.replaceFirst('of ', 'of\u00a0'),
                textAlign: TextAlign.right,
                style: style.copyWith(color: c.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _ordinal(int n) => switch (n % 100) {
  11 || 12 || 13 => '${n}th',
  _ => switch (n % 10) {
    1 => '${n}st',
    2 => '${n}nd',
    3 => '${n}rd',
    _ => '${n}th',
  },
};

/// A sender's initial in their colour, 20 dp.
class _Avatar extends StatelessWidget {
  const _Avatar(this.sender);
  final LinkSender sender;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Container(
      width: 20,
      height: 20,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: profileBg(c, sender.colour),
        border: Border.all(color: c.outlineVariant),
      ),
      child: Text(
        sender.shown.characters.first,
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          fontSize: captionSize,
          height: 1,
          fontWeight: FontWeight.bold,
          color: profileFg(c, sender.colour),
        ),
      ),
    );
  }
}
