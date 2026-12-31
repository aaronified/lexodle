import 'dart:math';

import 'package:flutter/material.dart';

import 'app_log.dart';
import 'daily.dart';
import 'history.dart';
import 'l10n/tr.dart';
import 'logic.dart';
import 'modes.dart';
import 'players.dart' show EveryoneNumbers, EveryoneRow;
import 'profile_sheet.dart';
import 'replay.dart';
import 'share_link.dart';
import 'stats.dart' show GroupNumbers, Groups;
import 'stats_ui.dart' show GroupTable, TriesBars;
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
    this.hinted = false,
  });
  final int guesses;
  final bool solved;
  final double? skill, luck, risk;
  final bool pending;

  /// Whether a hint was used, for one whose numbers the server gave.
  final bool hinted;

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
  given: g.given,
);

/// The word a mastermind settled on for [guesses]: its replies are worked out
/// again as the game gave them (see game.dart). Null when they cannot be (a free
/// mastermind draws its replies at random).
String? mastermindAnswer(WordBank bank, GameRow g, List<String> guesses) {
  if (!g.largest && g.daily.isEmpty) return null;
  var eligible = lawOfGame(bank, g).eligible;
  final plain = bank.language.code == 'en';
  final marks = <List<Mark>>[];
  final day = g.daily.isNotEmpty
      ? g.daily
      : dailyDate(DateTime.fromMillisecondsSinceEpoch(g.at));
  bool can(String w) => bank.canAnswer(w, day);
  for (final (i, word) in guesses.indexed) {
    final m = g.largest
        ? mastermindLargest(eligible, word, can: can)
        : mastermindDailyAnswer(
            bank.on(g.daily),
            g.daily,
            guesses.take(i).toList(),
            marks,
            word,
          );
    if (m.every((x) => x == Mark.correct)) {
      return i == guesses.length - 1 ? word : null;
    }
    marks.add(m);
    eligible = filterEligible(eligible, word, m, plain: plain);
  }
  return eligible.where(can).firstOrNull ?? eligible.firstOrNull;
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
  if (words.any((w) => w.length != g.length || !bank.had(w))) {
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
    final answer = mastermindAnswer(bank, g, words);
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
  _Sender(this.sender, this.suffix);
  final LinkSender sender;

  /// What tells this name from another of the same name, or ''.
  final String suffix;

  String get label => '${sender.shown}$suffix';

  /// Null until the guesses have been replayed.
  CompareNumbers? numbers;

  bool get hinted => sender.hinted.isNotEmpty || (numbers?.hinted ?? false);
}

class CompareSection extends StatefulWidget {
  const CompareSection({
    super.key,
    required this.bank,
    required this.game,
    required this.senders,
    required this.mine,
    required this.measures,
    this.everyone,
    this.stats = const Groups(),
    this.known = const {},
    this.words = false,
  });
  final WordBank bank;

  /// The numbers of everyone else who played this daily; null when
  /// they are not known (no daily, not signed in, offline).
  final EveryoneNumbers? everyone;

  /// What the results of the friends and of everyone add up to.
  final Groups<GroupNumbers> stats;

  /// The numbers of the senders the server gave them of: their guesses need no
  /// replay.
  final Map<LinkSender, CompareNumbers> known;

  /// Whether the number compared is of words solved, the most first (blitz), not
  /// of tries.
  final bool words;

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
  List<_Sender> _senders = const [];

  /// The senders picked by their pills; none means everyone.
  final _picked = <_Sender>{};

  @override
  void initState() {
    super.initState();
    _fill();
  }

  void _fill() {
    _picked.clear();
    _replayed.clear();
    final all = widget.senders
        .where((s) => s.guesses.isNotEmpty || widget.known.containsKey(s))
        .toList();
    final names = <String, int>{};
    for (final s in all) {
      names[s.shown] = (names[s.shown] ?? 0) + 1;
    }
    _senders = [
      for (final s in all)
        _Sender(s, names[s.shown]! > 1 ? ' ${s.id.substring(0, 2)}' : '')
          ..numbers = widget.known[s],
    ];
    WidgetsBinding.instance.addPostFrameCallback((_) => _work());
  }

  /// The senders replayed, each in the game it played.
  final _replayed = <_Sender, GameRow>{};
  bool _scoring = false;

  @override
  void didUpdateWidget(CompareSection old) {
    super.didUpdateWidget(old);
    // more is known of the others
    if (!identical(widget.senders, old.senders)) return _fill();
    // skill and risk can unlock while the sheet is up
    if (widget.measures && !old.measures) _score();
  }

  Future<void> _work() async {
    final senders = _senders;
    for (final s in List.of(senders)) {
      if (s.numbers != null) continue;
      try {
        final r = _replaySender(widget.bank, widget.game, s.sender.guesses);
        if (r != null) {
          s.numbers = r.numbers;
          _replayed[s] = r.row;
          continue;
        }
        appLog.w('compare', 'left out a sender: not replayable');
      } catch (e) {
        appLog.w('compare', 'could not replay a sender: ${e.runtimeType}');
      }
      senders.remove(s);
    }
    if (!mounted || !identical(senders, _senders)) return;
    setState(() {});
    if (widget.measures) await _score();
  }

  Future<void> _score() async {
    // (nothing replayed yet: [_work] calls this once it has)
    if (_scoring || _replayed.isEmpty) return;
    _scoring = true;
    // the first guess is made in one position for every sender
    final senders = _senders;
    final opening = <String, Landscape>{};
    for (final MapEntry(key: s, value: row) in List.of(_replayed.entries)) {
      if (!mounted || !identical(senders, _senders)) break;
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
    _scoring = false;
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
    if (_senders.isEmpty && widget.everyone == null) {
      return const SizedBox.shrink();
    }
    final c = Theme.of(context).colorScheme;
    final shown = [
      for (final s in _senders)
        if (_picked.isEmpty || _picked.contains(s)) s,
    ];
    final limit = widget.words ? 0 : widget.game.tries;
    final most = limit > 0
        ? limit + 1
        : [
            widget.mine.guesses,
            for (final s in shown) s.numbers?.guesses ?? 0,
            if (_picked.isEmpty)
              for (final r in widget.everyone?.rows ?? const <EveryoneRow>[])
                r.score ?? 0,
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
        Caption(tr.gameHowYouCompare),
        const SizedBox(height: 4),
        ..._together(),
        if (_senders.isNotEmpty)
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
          low: widget.words ? 0 : 1,
          high: most.toDouble(),
          value: (n) => n.tries(limit).toDouble(),
          fewer: !widget.words,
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

  /// What everyone and the friends add up to, beside the player's own numbers.
  List<Widget> _together() {
    final stats = widget.stats, mine = widget.mine;
    if (stats.isEmpty) return const [];
    String whole(double? v) => v == null
        ? mine.pending
              ? '…'
              : '–'
        : '${v.round()}';
    return [
      if (stats.everyone case final all? when widget.game.tries > 0)
        TriesBars(
          all,
          tries: widget.game.tries,
          mine: mine.solved ? mine.guesses : 0,
        ),
      const SizedBox(height: 6),
      GroupTable(
        stats,
        words: widget.words,
        measures: widget.measures,
        risk: !widget.game.mode.multi,
        you: [
          mine.solved ? '✓' : '✕',
          mine.solved ? '${mine.guesses}' : '–',
          whole(mine.skill),
          mine.luck == null ? '–' : luckText(mine.luck!),
          whole(mine.risk),
        ],
      ),
      const SizedBox(height: 14),
    ];
  }

  /// Where one of everyone is on the line of the tries: not solved is one more
  /// than the limit, and not on the line of a game with no limit.
  double? _triesOf(EveryoneRow r) => widget.words
      ? (r.score ?? 0).toDouble()
      : (r.score ?? (widget.game.tries > 0 ? widget.game.tries + 1 : null))
            ?.toDouble();

  /// A place among everyone or the friends, its icon before it.
  Widget _placeLine(ColorScheme c, IconData icon, String text, Color ink) =>
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerRight,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: c.onSurfaceVariant),
            const SizedBox(width: 5),
            Text(
              text,
              style: TextStyle(fontSize: captionSize, color: ink),
            ),
          ],
        ),
      );

  Widget _pill(ColorScheme c, _Sender? s) {
    final on = s == null ? _picked.isEmpty : _picked.contains(s);
    final hinted = s != null && s.hinted;
    return Semantics(
      button: true,
      selected: on,
      label: s == null
          ? tr.gameEveryone
          : hinted
          ? tr.gameUsedHint(s.label)
          : s.label,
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
                if (s != null) ...[
                  SenderAvatar(s.sender),
                  const SizedBox(width: 6),
                ],
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 118),
                  child: Text(
                    s?.sender.shown ?? tr.gameEveryone,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: captionSize),
                  ),
                ),
                // (after the name, so a long one does not cut it off)
                if (s != null && s.suffix.isNotEmpty)
                  Text(s.suffix, style: const TextStyle(fontSize: captionSize)),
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
        isTries && !n.solved && !widget.words
        ? '✕'
        : (text ?? (x) => '${x.round()}')(v);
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
      rank = safest && widget.everyone == null
          ? (better == 0 ? tr.gameSafest : tr.gamePlaceSafest(place))
          : tr.gamePlaceOf(place, ranked);
    }
    // everyone's: the ticks on the line, and the place among them
    final crowd = _picked.isNotEmpty || widget.everyone == null
        ? const <double>[]
        : [
            for (final r in widget.everyone!.rows)
              ?switch (name) {
                'tries' => _triesOf(r),
                'skill' => r.skill,
                'luck' => r.luck,
                _ => r.risk,
              },
          ];
    String? overall;
    if (crowd.isNotEmpty && my != null) {
      final ahead = crowd.where(
        (v) => fewer ? v.round() < my.round() : v.round() > my.round(),
      );
      // (you are not in it)
      overall = tr.gamePlaceOf(_ordinal(ahead.length + 1), crowd.length + 1);
    }
    final myText = my != null ? say(mine, my) : (pending(mine) ? '…' : '–');

    // the metric's name as shown; [name] stays its id
    final word = switch (name) {
      'tries' => widget.words ? tr.playersWords : tr.gameTries,
      'skill' => tr.gameSkill,
      'luck' => tr.gameLuck,
      _ => tr.gameRisk,
    };

    String theirs(_Sender s) {
      final n = s.numbers;
      final hinted = isTries && s.hinted;
      if (pending(n)) {
        return hinted
            ? tr.gameStillWorkingHinted(s.label)
            : tr.gameStillWorking(s.label);
      }
      final v = value(n!);
      final t = v == null
          ? tr.gameNone
          : (isTries && !n.solved && !widget.words
                ? tr.gameNotSolved
                : say(n, v));
      return hinted ? tr.gameValueHinted(s.label, t) : '${s.label} $t';
    }

    final myself = isTries && !mine.solved && !widget.words
        ? tr.gameNotSolved
        : myText;
    final others = shown.map(theirs).join(', ');
    var said = waiting || rank.isEmpty
        ? tr.gameCompareSaid(word, myself, others)
        : tr.gameCompareSaidRanked(word, myself, others, rank);
    if (overall != null) said = '$said, ${tr.gameEveryone} $overall';

    double place(double v) => high <= low
        ? .5
        : ((v - low) / (high - low)).clamp(.04, .96).toDouble();
    final values = <(LinkSender, double)>[
      for (final s in shown)
        if (!pending(s.numbers))
          if (value(s.numbers!) case final v?) (s.sender, v),
    ];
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
              width: 88,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  '$word $myText',
                  style: style.copyWith(
                    color: color,
                    fontWeight: FontWeight.bold,
                  ),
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
                    final dots = _spread(
                      values,
                      mine: my,
                      place: place,
                      width: w,
                    );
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
                        for (final (v, n) in _ticks(crowd, place))
                          Positioned(
                            left: v * w - 1,
                            top: 21.5 - 3.0 - n,
                            height: 7.0 + 2 * n,
                            width: 2,
                            child: ColoredBox(
                              color: c.onSurfaceVariant.withValues(alpha: .7),
                            ),
                          ),
                        for (final (s, at) in dots)
                          Positioned(
                            key: ValueKey('compare-dot-$name-${s.id}'),
                            left: at * w - 10,
                            top: 24,
                            child: SenderAvatar(s),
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
                                  tr.gameYou,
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
              width: 92,
              child: overall == null
                  ? Text(
                      // (a long one wraps before "of", not after it)
                      !safest && !waiting
                          ? rank.replaceFirst(RegExp(r' (?=\S+$)'), '\u00a0')
                          : rank,
                      textAlign: TextAlign.right,
                      style: style.copyWith(color: c.onSurfaceVariant),
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        _placeLine(c, Icons.public, overall, c.onSurface),
                        if (shown.isNotEmpty)
                          _placeLine(c, Icons.group, rank, c.onSurfaceVariant),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Where everyone's ticks go on a line: a place once, longer the more players
/// share it.
List<(double, double)> _ticks(
  List<double> values,
  double Function(double) place,
) {
  final at = <double, int>{};
  for (final v in values) {
    final x = place(v.roundToDouble());
    at[x] = (at[x] ?? 0) + 1;
  }
  return [for (final e in at.entries) (e.key, min(e.value - 1, 5).toDouble())];
}

/// Where each sender's circle is drawn on a line [width] wide: at [place] of
/// its value, moved just enough to keep the initials apart. The order of the
/// values is kept, and a value below [mine] moves left, away from "you".
List<(LinkSender, double)> _spread(
  List<(LinkSender, double)> values, {
  required double? mine,
  required double Function(double) place,
  required double width,
}) {
  if (values.isEmpty) return const [];
  final sorted = List.of(values)..sort((a, b) => a.$2.compareTo(b.$2));
  final n = sorted.length;
  // 14 dp shows an initial; closer when there is no room for them all
  final gap = min(max(.06, 14 / max(width, 1)), n > 1 ? .92 / (n - 1) : .92);
  final x = [for (final (_, v) in sorted) place(v)];
  final below = mine == null ? 0 : sorted.where((d) => d.$2 < mine).length;
  for (var i = below - 2; i >= 0; i--) {
    x[i] = min(x[i], x[i + 1] - gap);
  }
  for (var i = 0; i < n; i++) {
    x[i] = max(x[i], i == 0 ? .04 : x[i - 1] + gap);
  }
  for (var i = n - 1; i >= 0; i--) {
    x[i] = min(x[i], i == n - 1 ? .96 : x[i + 1] - gap);
  }
  return [for (var i = 0; i < n; i++) (sorted[i].$1, x[i])];
}

String _ordinal(int n) => tr.gameOrdinal(switch (n % 100) {
  _ when n == 1 => 'one',
  // Catalan has forms of their own for the third and the fourth alone
  _ when n == 3 => 'third',
  _ when n == 4 => 'fourth',
  11 || 12 || 13 => 'th',
  _ => switch (n % 10) {
    1 => 'st',
    2 => 'nd',
    3 => 'rd',
    _ => 'th',
  },
}, n);

/// A sender's initial in their colour.
class SenderAvatar extends StatelessWidget {
  const SenderAvatar(
    this.sender, {
    super.key,
    this.size = 20,
    this.edge,
    this.halo,
    this.fill,
    this.ink,
  });
  final LinkSender sender;
  final double size;

  /// The edge, when not the hairline.
  final Border? edge;

  /// A ring of this colour round it, to tell it from what it lies on.
  final Color? halo;

  /// The circle and the initial, when not the sender's colours.
  final Color? fill, ink;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: fill ?? profileBg(c, sender.colour),
        border: edge ?? Border.all(color: c.outlineVariant),
        boxShadow: [
          if (halo case final h?) BoxShadow(color: h, spreadRadius: 1.5),
        ],
      ),
      child: Text(
        sender.shown.characters.first,
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          fontSize: captionSize,
          height: 1,
          fontWeight: FontWeight.bold,
          color: ink ?? profileFg(c, sender.colour),
        ),
      ),
    );
  }
}
