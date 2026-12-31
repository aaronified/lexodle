import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'analysis.dart';
import 'app_log.dart';
import 'daily.dart';
import 'earned_rows.dart';
import 'game_timer.dart' show formatElapsed;
import 'history.dart';
import 'logic.dart';
import 'mode_filter.dart';
import 'main.dart';
import 'modes.dart';
import 'open_review.dart';
import 'page_sheet.dart';
import 'sheet_language.dart';
import 'period_chart.dart';
import 'mode_wheel.dart' show modeIconName;
import 'playstyle.dart' show classify, habitsOfGames, hasPlaystyle;
import 'puzzle.dart';
import 'replay.dart';
import 'routes.dart';
import 'share_puzzle.dart';
import 'stats.dart';
import 'stats_ui.dart' show GroupChart, GroupLegend, groupLines;
import 'store.dart' show earnedFrom;
import 'tonal.dart';
import 'ui.dart';
import 'ui_kit.dart';
import 'words.dart';
import 'l10n/tr.dart';

/// How many games the list shows at first, and how many more each press adds.
/// There can be thousands, so the rest are loaded as they are asked for.
const historyPageSize = 10;

/// The player's history: an analysis
/// of every game (overall, and week by week and month by month over the last 50
/// of each), then the games, newest first, ten at a time. A game opens its
/// review, rebuilt from the guesses. Games saved under an older version of the
/// maths are scored again, newest first, while the page is open.
class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  var _langs = <String, Language>{};
  int _done = 0, _total = 0;
  bool _opening = false;
  String _error = '';

  /// How many of the newest games the list shows.
  int _shown = historyPageSize;

  /// The language the page is about: each has its own games, playstyle and
  /// calendar. The one being played to begin with.
  String? get _lang => sheetLanguage.language;

  /// The mode the page is limited to (null: all of them).
  GameMode? _mode;

  @override
  void initState() {
    super.initState();
    WordBank.languages().then((ls) {
      if (!mounted) return;
      setState(() => _langs = {for (final l in ls) l.code: l});
      _rescore();
    });
  }

  /// Scores again, in the background, any game saved under older maths. There
  /// can be thousands, so it saves as it goes and can be left and picked up
  /// again: what is done stays done.
  Future<void> _rescore() async {
    final total = appState.history.stale().length;
    if (total == 0) return;
    setState(() {
      _done = 0;
      _total = total;
    });
    await rescoreStale(
      appState.history,
      (code) async {
        final l = _langs[code];
        return l == null ? null : WordBank.load(l);
      },
      onEach: (done, total) {
        if (done % 20 == 0) appState.saveHistory();
        if (mounted) setState(() => _done = done);
      },
      cancelled: () => !mounted,
    );
    // the numbers moved, so each language's playstyle is read again from them
    appState.saveHistory();
    for (final l in appState.playedLanguages) {
      for (final m in GameMode.values) {
        appState.updateStyle(lang: l, mode: m);
      }
    }
    appState.refresh();
    if (mounted) setState(() => _total = 0);
  }

  Future<void> _open(GameRow g) async {
    final lang = _langs[g.lang];
    if (lang == null || _opening) return;
    // (a practice game timed out before any guess has nothing to review)
    if (appState.history.guessesOf(g.id).isEmpty) return;
    setState(() {
      _opening = true;
      _error = '';
    });
    final why = await openGameReview(context, appState.history, g, lang);
    if (mounted) {
      setState(() {
        _opening = false;
        if (why != null) _error = why;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return SheetLanguageScope(
      child: PageSheet(
        title: tr.homeHistory,
        child: ListenableBuilder(
          listenable: Listenable.merge([appState, sheetLanguage]),
          builder: (context, _) {
            final h = appState.history;
            // the games of the language in view, oldest first
            final mine = [
              for (final g in h.games)
                if ((_lang == null || g.lang == _lang) &&
                    (_mode == null || g.mode == _mode))
                  g,
            ];
            final total = mine.length;
            final shown = min(_shown, total);
            final more = total - shown;
            // the cards, the note about the games, then the games (built
            // as they scroll into view), then the button for more
            const fixed = 5;
            return Stack(
              children: [
                ListView.builder(
                  padding: const EdgeInsets.fromLTRB(
                    pageMargin,
                    0,
                    pageMargin,
                    32,
                  ),
                  itemCount: fixed + shown + (more > 0 ? 1 : 0),
                  itemBuilder: (context, row) {
                    final i = row;
                    // (these are not const: a const widget is not rebuilt
                    // when this builder runs, and they must follow the
                    // history as it changes, after games are scored again)
                    // ignore: prefer_const_constructors
                    if (i == 0) {
                      return _Block(
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ModeFilter(
                              selected: _mode,
                              onSelect: (m) => setState(() {
                                _mode = m;
                                _shown = historyPageSize;
                              }),
                            ),
                          ],
                        ),
                      );
                    }
                    // ignore: prefer_const_constructors
                    if (i == 1) return _Block(_Overall(_lang, _mode));
                    if (i == 3) {
                      return _Block(_PlaystyleRow(_lang, _mode));
                    }
                    if (i == 2) {
                      return _Block(
                        _Trend(
                          _lang,
                          _mode,
                          key: ValueKey('trend-$_lang-${_mode?.name}'),
                        ),
                      );
                    }
                    if (i == 4) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_total > 0)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(2, 28, 2, 0),
                              child: Caption(tr.homeRescoring(_done, _total)),
                            ),
                          SectionLabel(
                            total == 0 ? tr.homeNoGamesYet : tr.homeYourGames,
                            first: _total > 0,
                          ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (_error.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    _error,
                                    style: TextStyle(color: c.error),
                                  ),
                                ],
                                if (total == 0)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 12),
                                    child: Text(
                                      tr.homeFinishAGame,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: c.onSurface.withValues(
                                          alpha: dimAlpha,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      );
                    }
                    final k = row - fixed;
                    if (k < shown) {
                      // newest first: the list is the history read backwards
                      final g = mine[total - 1 - k];
                      final last = k == shown - 1;
                      // the games are one group: 2 px between the rows, the
                      // first and last with the container's round corners
                      return Padding(
                        padding: EdgeInsets.only(bottom: last ? 0 : 2),
                        child: _GameTile(
                          key: ValueKey('game-${g.id}'),
                          game: g,
                          language: _langs[g.lang],
                          first: k == 0,
                          last: last,
                          onTap: () => _open(g),
                        ),
                      );
                    }
                    final next = min(historyPageSize, more);
                    return Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: OutlinedButton(
                          key: const ValueKey('load-more'),
                          onPressed: () =>
                              setState(() => _shown += historyPageSize),
                          child: Text(tr.homeLoadMore(next, more)),
                        ),
                      ),
                    );
                  },
                ),
                if (_opening)
                  const Positioned.fill(
                    child: Center(child: CircularProgressIndicator()),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// A card's place in the list: the space under it.
class _Block extends StatelessWidget {
  const _Block(this.child);
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.only(bottom: 12), child: child);
}

/// Every game kept, added up: always there, however many there are.
class _Overall extends StatelessWidget {
  const _Overall(this.lang, this.mode);

  /// The language it adds up (null: all of them), and the mode (null: all of them).
  final String? lang;
  final GameMode? mode;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final h = appState.history;
    final s = summarise(h, [
      for (final g in h.scoredGames)
        if ((lang == null || g.lang == lang) &&
            (mode == null || g.mode == mode))
          g,
    ]);
    final dim = TextStyle(
      fontSize: captionSize,
      color: c.onSurface.withValues(alpha: dimAlpha),
    );
    String whole(double? v) => v == null ? '–' : v.round().toString();
    // the mode with the most games, and how many of the games are in it
    final games = [
      for (final g in h.scoredGames)
        if ((lang == null || g.lang == lang) &&
            (mode == null || g.mode == mode))
          g,
    ];
    final counts = <GameMode, int>{};
    for (final g in games) {
      counts[g.mode] = (counts[g.mode] ?? 0) + 1;
    }
    GameMode? top;
    for (final e in counts.entries) {
      if (top == null || e.value > counts[top]!) top = e.key;
    }
    return TonalCard(
      key: const ValueKey('overall'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Caption(
            mode == null ? tr.homeOverall : tr.homeOverallMode(mode!.label),
          ),
          const SizedBox(height: 12),
          StatsStrip(
            keyPrefix: 'overall',
            ids: const ['games', 'won', 'skill', 'risk'],
            [
              ('${s.games}', tr.homeGames, null),
              (s.games == 0 ? '–' : '${s.winRate.round()}%', tr.homeWon, null),
              (
                whole(s.scored == 0 ? null : s.skill),
                tr.gameSkill,
                skillColor(c),
              ),
              (whole(s.risk), tr.gameRisk, riskColor(c)),
            ],
          ),
          const SizedBox(height: 8),
          s.games == 0 || top == null
              ? Text(
                  tr.homeNothingToAdd,
                  key: const ValueKey('overall-line'),
                  style: dim,
                )
              : Text.rich(
                  TextSpan(
                    children: [
                      metricSpan(
                        c,
                        tr.gameLuckValue(
                          s.scored == 0 ? '–' : luckText(s.luck),
                        ),
                        'luck',
                      ),
                      TextSpan(
                        text: tr.homeGuessesMean(
                          s.meanTries == null
                              ? '–'
                              : s.meanTries!.toStringAsFixed(1),
                        ),
                      ),
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: TablerIcon(
                          modeIconName(top),
                          key: const ValueKey('overall-mode-icon'),
                          size: 14,
                          color: c.onSurface.withValues(alpha: dimAlpha),
                        ),
                      ),
                      TextSpan(text: ' ${counts[top]}/${s.games}'),
                    ],
                  ),
                  key: const ValueKey('overall-line'),
                  style: dim,
                ),
          if (s.stale > 0) ...[
            const SizedBox(height: 4),
            Text(
              tr.homeStale(s.stale),
              key: const ValueKey('overall-stale'),
              style: dim,
            ),
          ],
        ],
      ),
    );
  }
}

/// The playstyle of the language and mode in view, as a card of its own under
/// the plot: its icon, name and a chevron. It opens the playstyle screen.
class _PlaystyleRow extends StatelessWidget {
  const _PlaystyleRow(this.lang, this.mode);
  final String? lang;
  final GameMode? mode;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final h = appState.history;
    final p = mode == null
        ? classify(habitsOfGames(h, h.recent(null, 100, lang)))
        : hasPlaystyle(mode!)
        ? (lang == null
              ? classify(habitsOfGames(h, h.recent(mode, 100, null)))
              : appState.styleOf(lang!, mode!))
        : null;
    return GroupedList(
      rows: [
        GroupRow(
          key: const ValueKey('playstyle-row'),
          leading: TonalTile(
            p?.icon ?? 'puzzle',
            big: true,
            color: p == null
                ? c.onSurface.withValues(alpha: dimAlpha)
                : behaviourColor(c, p.early.label),
          ),
          title: Text(
            p?.name ?? tr.homeNotRated,
            key: const ValueKey('playstyle-row-name'),
          ),
          subtitle: Text(tr.homeYourPlaystyle),
          onTap: () {
            try {
              Navigator.pushNamed(context, Routes.playstyle);
            } catch (e) {
              appLog.w('history', 'playstyle: ${e.runtimeType}');
            }
          },
        ),
      ],
    );
  }
}

/// A line's name as shown; its [PeriodSeries.label] stays the colour's id.
String _seriesName(PeriodSeries s) => switch (s) {
  PeriodSeries.skill => tr.gameSkill,
  PeriodSeries.luck => tr.gameLuck,
  PeriodSeries.risk => tr.gameRisk,
};

/// The range of the trend plot.
enum _Range { days, weeks, months }

/// The last [count] local days, oldest first, the last of them [today]: a
/// period for each day, empty when nothing was played (a gap in the plot). Games
/// dated after [today] are counted in the last. The label, start and end are
/// the date itself.
List<Period> dailyPeriods(
  History h,
  String today, {
  int count = 50,
  String? lang,
  GameMode? mode,
}) {
  final byDate = <String, List<GameRow>>{};
  for (final g in h.scoredGames) {
    if (lang != null && g.lang != lang) continue;
    if (mode != null && g.mode != mode) continue;
    var d = dailyDate(DateTime.fromMillisecondsSinceEpoch(g.at, isUtc: true));
    if (d.compareTo(today) > 0) d = today;
    byDate.putIfAbsent(d, () => []).add(g);
  }
  return [
    for (var i = count - 1; i >= 0; i--)
      () {
        final d = dailyShift(today, -i);
        final games = byDate[d] ?? const <GameRow>[];
        return Period(
          label: d,
          start: d,
          end: d,
          stats: summarise(h, games),
          style: classify(
            habitsOfGames(h, [
              for (final g in games)
                if (hasPlaystyle(g.mode)) g,
            ]),
          ),
        );
      }(),
  ];
}

/// How play changed over time: a bar for each of the last 50 days, weeks or months,
/// for skill, risk, share won or games, and what was in the one picked.
class _Trend extends StatefulWidget {
  const _Trend(this.lang, this.mode, {super.key});

  /// The language whose periods it draws, and the mode (null: all of them).
  final String? lang;
  final GameMode? mode;

  @override
  State<_Trend> createState() => _TrendState();
}

class _TrendState extends State<_Trend> {
  // the range the player left it on
  _Range _range = _Range.values[appState.historyRange.clamp(0, 2)];

  /// The lines drawn: all three to begin with.
  final _shown = <PeriodSeries>{...PeriodSeries.values};

  /// The period picked (null: the last, which is the one running now).
  int? _picked;

  /// The one measure drawn for the player, their friends and everyone; null:
  /// the player's own lines.
  PeriodSeries? _with;

  @override
  void initState() {
    super.initState();
    socialStats.addListener(_known);
  }

  @override
  void dispose() {
    socialStats.removeListener(_known);
    super.dispose();
  }

  void _known() => setState(() {});

  // working the periods out reads every game, so it is done again only when the
  // history, the day or the choice of days, weeks or months has changed
  List<Period>? _periods;
  Object? _key;

  List<Period> _periodsNow() {
    final h = appState.history;
    final today = dailyDate();
    final key = (
      h.scoredGames.length,
      h.scoredGames.isEmpty ? -1 : h.scoredGames.last.id,
      h.stale().length,
      _range,
      today,
      widget.lang,
      widget.mode,
    );
    if (_periods == null || _key != key) {
      _periods = switch (_range) {
        _Range.days => dailyPeriods(
          h,
          today,
          lang: widget.lang,
          mode: widget.mode,
        ),
        _Range.weeks => weeklyPeriods(
          h,
          today,
          lang: widget.lang,
          mode: widget.mode,
        ),
        _Range.months => monthlyPeriods(
          h,
          today,
          lang: widget.lang,
          mode: widget.mode,
        ),
      };
      _key = key;
    }
    return _periods!;
  }

  void _setRange(_Range range) {
    if (range == _range) return;
    appState.setHistoryRange(range.index);
    setState(() {
      _range = range;
      _picked = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final periods = _periodsNow();
    final sel = (_picked ?? periods.length - 1).clamp(0, periods.length - 1);
    final p = periods[sel];
    final dim = TextStyle(
      fontSize: captionSize,
      color: c.onSurface.withValues(alpha: dimAlpha),
    );
    final from = [for (final p in periods) p.start];
    unawaited(
      socialStats.loadTrend(from, lang: widget.lang, mode: widget.mode),
    );
    final others = socialStats.trend(
      from,
      lang: widget.lang,
      mode: widget.mode,
    );

    // for each line drawn, the change on the last period before this one that
    // had something to show
    final changes = <PeriodSeries, String>{};
    for (final series in PeriodSeries.values) {
      if (!_shown.contains(series)) continue;
      final now = series.of(p.stats);
      if (now == null) continue;
      for (var j = sel - 1; j >= 0; j--) {
        final before = series.of(periods[j].stats);
        if (before == null) continue;
        final d = (now - before).round();
        changes[series] = d == 0
            ? tr.homeNoChange
            : '${d > 0 ? '+' : '−'}${d.abs()}'
                  '${series == PeriodSeries.luck ? '%' : ''}';
        break;
      }
    }

    final s = p.stats;
    String whole(double? v) => v == null ? '–' : v.round().toString();
    return TonalCard(
      key: const ValueKey('trend'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // the heading keeps two fifths of the card: the ranges shrink
          // before a long language squeezes it to a letter or two a line
          LayoutBuilder(
            builder: (context, box) => Row(
              children: [
                Expanded(
                  child: Caption(switch (_range) {
                    _Range.days => tr.homeLastDays(periods.length),
                    _Range.weeks => tr.homeLastWeeks(periods.length),
                    _Range.months => tr.homeLastMonths(periods.length),
                  }),
                ),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: box.maxWidth * .6),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      children: [
                        for (final (i, r) in _Range.values.indexed) ...[
                          if (i > 0) const SizedBox(width: 4),
                          _RangePill(
                            switch (r) {
                              _Range.days => tr.homeDays,
                              _Range.weeks => tr.homeWeeks,
                              _Range.months => tr.homeMonths,
                            },
                            selected: _range == r,
                            onTap: () => _setRange(r),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // (still there while the numbers of another range are on their way)
          if (_with != null || !(others?.isEmpty ?? true)) ...[
            SegmentTrack(
              items: [
                (
                  tr.statsYours,
                  _with == null,
                  () => setState(() => _with = null),
                  const ValueKey('trend-yours'),
                ),
                (
                  tr.playersWithOthers,
                  _with != null,
                  () => setState(() => _with ??= PeriodSeries.skill),
                  const ValueKey('trend-with'),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          if (_with case final one?)
            ..._together(c, one, periods, sel, others, dim)
          else ...[
            PeriodChart(
              periods: periods,
              shown: _shown,
              selected: sel,
              onSelect: (i) => setState(() => _picked = i),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const SizedBox(width: 28),
                Text(
                  periods.first.label,
                  style: dim.copyWith(fontSize: captionSize),
                ),
                const Spacer(),
                Text(tr.homeNow, style: dim.copyWith(fontSize: captionSize)),
              ],
            ),
            const SizedBox(height: 10),
            // the legend, which also switches each line on and off; luck is drawn
            // about the middle line, which is a luck of 0%
            Wrap(
              spacing: 8,
              children: [
                for (final series in PeriodSeries.values)
                  _SeriesPill(
                    switch (series) {
                      PeriodSeries.luck => tr.homeLuckMiddle,
                      _ => _seriesName(series),
                    },
                    key: ValueKey('series-${series.name}'),
                    shown: _shown.contains(series),
                    color: seriesColors(c)[series]!,
                    style: isColourBlind(c) ? lineStyleOf(series) : null,
                    onTap: () => setState(() {
                      if (!_shown.remove(series)) _shown.add(series);
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              _range == _Range.weeks ? tr.homeRange(p.start, p.end) : p.label,
              key: const ValueKey('period-label'),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 2),
            Text.rich(
              s.isEmpty
                  ? TextSpan(text: tr.homeNoGames)
                  : TextSpan(
                      children: [
                        TextSpan(
                          text: tr.homePeriodGames(s.games, s.winRate.round()),
                        ),
                        metricSpan(
                          c,
                          tr.gameSkillValue(
                            whole(s.scored == 0 ? null : s.skill),
                          ),
                          'skill',
                        ),
                        const TextSpan(text: ' · '),
                        metricSpan(c, tr.homeRiskValue(whole(s.risk)), 'risk'),
                        const TextSpan(text: ' · '),
                        metricSpan(
                          c,
                          tr.gameLuckValue(
                            s.scored == 0 ? '–' : luckText(s.luck),
                          ),
                          'luck',
                        ),
                      ],
                    ),
              key: const ValueKey('period-detail'),
              style: const TextStyle(fontSize: captionSize, height: 1.4),
            ),
            if (changes.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text.rich(
                TextSpan(
                  children: [
                    for (final (i, e) in changes.entries.indexed) ...[
                      if (i > 0) const TextSpan(text: ' · '),
                      metricSpan(
                        c,
                        '${_seriesName(e.key)} ${e.value}',
                        e.key.label,
                      ),
                    ],
                    TextSpan(
                      text:
                          ' ${switch (_range) {
                            _Range.days => tr.homeOnLastDay,
                            _Range.weeks => tr.homeOnLastWeek,
                            _Range.months => tr.homeOnLastMonth,
                          }}',
                    ),
                  ],
                ),
                key: const ValueKey('period-change'),
                style: dim,
              ),
            ],
          ],
        ],
      ),
    );
  }

  /// One measure over the periods: the player's line, friends' and everyone's.
  List<Widget> _together(
    ColorScheme c,
    PeriodSeries one,
    List<Period> periods,
    int sel,
    Groups<List<TrendNumbers?>>? others,
    TextStyle dim,
  ) {
    double? of(TrendNumbers? g) => switch (one) {
      PeriodSeries.skill => g?.skill,
      PeriodSeries.luck => g?.luck,
      PeriodSeries.risk => g?.risk,
    };
    final lines = groupLines(
      c,
      you: [for (final p in periods) one.of(p.stats)],
      friends: others?.friends?.map(of).toList(),
      everyone: others?.everyone?.map(of).toList(),
    );
    final luck = one == PeriodSeries.luck;
    final p = periods[sel];
    final friends = others?.friends?[sel], all = others?.everyone?[sel];
    return [
      GroupLegend(lines, sel, luck ? luckText : (v) => '${v.round()}'),
      const SizedBox(height: 10),
      GroupChart(
        lines: lines,
        low: luck ? -50 : 0,
        high: luck ? 50 : 100,
        marks: luck ? const [-50, 0, 50] : const [0, 50, 100],
        text: luck ? luckText : null,
        selected: sel,
        onSelect: (i) => setState(() => _picked = i),
      ),
      const SizedBox(height: 4),
      Row(
        children: [
          const SizedBox(width: 36),
          Text(periods.first.label, style: dim),
          const Spacer(),
          Text(tr.homeNow, style: dim),
        ],
      ),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        children: [
          for (final s in PeriodSeries.values)
            _SeriesPill(
              _seriesName(s),
              key: ValueKey('with-${s.name}'),
              shown: s == one,
              color: seriesColors(c)[s]!,
              style: null,
              onTap: () => setState(() => _with = s),
            ),
        ],
      ),
      const SizedBox(height: 12),
      Text(
        _range == _Range.weeks ? tr.homeRange(p.start, p.end) : p.label,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 2),
      Text(
        [
          tr.statsGames(tr.gameYou, p.stats.games),
          if (friends != null)
            tr.statsGamesEach(
              tr.playersFriendCount(friends.players),
              max(1, friends.games.round()),
            ),
          if (all != null)
            tr.statsGamesEach(
              tr.statsAll(all.players),
              max(1, all.games.round()),
            ),
        ].join(' · '),
        key: const ValueKey('with-detail'),
        style: const TextStyle(fontSize: captionSize, height: 1.4),
      ),
    ];
  }
}

/// The day, week or month of the trend card: a small tonal pill, 30 high, the
/// one picked in the secondary container.
class _RangePill extends StatelessWidget {
  const _RangePill(this.label, {required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return _Pill(
      label,
      height: 30,
      selected: selected,
      onTap: onTap,
      fill: selected ? c.secondaryContainer : tonesOf(context).s2,
      textColor: selected
          ? c.onSecondaryContainer
          : c.onSurface.withValues(alpha: dimAlpha),
      bold: selected,
    );
  }
}

/// A line's switch in the legend: a tonal pill, 36 high, its name in the line's
/// colour while the line is drawn, dim while it is off.
class _SeriesPill extends StatelessWidget {
  const _SeriesPill(
    this.label, {
    super.key,
    required this.shown,
    required this.color,
    required this.style,
    required this.onTap,
  });
  final String label;
  final bool shown;
  final Color color;

  /// The line's style, shown beside its name; null with the colour-blind
  /// setting off.
  final LineStyle? style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return _Pill(
      label,
      height: 36,
      selected: shown,
      onTap: onTap,
      fill: tonesOf(context).s2,
      textColor: shown ? color : c.onSurface.withValues(alpha: dimAlpha),
      bold: false,
      leading: style == null
          ? null
          : LineSample(
              style: style!,
              color: shown ? color : c.onSurface.withValues(alpha: dimAlpha),
            ),
    );
  }
}

/// A pill of the trend card. Its tap area is 44 high, whatever the pill's
/// [height], so the target stays large enough to press.
class _Pill extends StatelessWidget {
  const _Pill(
    this.label, {
    required this.height,
    required this.selected,
    required this.onTap,
    required this.fill,
    required this.textColor,
    required this.bold,
    this.leading,
  });
  final Widget? leading;
  final String label;
  final double height;
  final bool selected;
  final VoidCallback onTap;
  final Color fill;
  final Color textColor;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    const shape = StadiumBorder();
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: SizedBox(
        height: 44,
        // a width factor of 1, so a pill in a Wrap takes its own width and
        // the pills sit in a row, not one to a line
        child: Center(
          widthFactor: 1,
          child: Material(
            color: fill,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              customBorder: shape,
              onTap: onTap,
              child: SizedBox(
                height: height,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Center(
                    widthFactor: 1,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (leading != null) ...[
                          leading!,
                          const SizedBox(width: 6),
                        ],
                        Text(
                          label,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: captionSize,
                            fontWeight: bold
                                ? FontWeight.w700
                                : FontWeight.w400,
                            color: textColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _date(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

/// One game of the list: two lines a side, the date and tag over the answer and
/// what it earned, the result and time ("3/6 · 1:42") over the skill.
class _GameTile extends StatelessWidget {
  const _GameTile({
    super.key,
    required this.game,
    required this.language,
    required this.onTap,
    this.first = false,
    this.last = false,
  });
  final GameRow game;
  final Language? language;
  final VoidCallback onTap;

  /// The first and last rows of the list: they take the container's round
  /// corners on their outer side, the rows between have nearly square ones.
  final bool first;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final rows = appState.history.guessesOf(game.id);
    // a single-board guess with one word left has no skill to speak of
    final scored = [
      for (final r in rows)
        if (game.mode.multi || r.before > 1) r.skill,
    ];
    final skill = scored.isEmpty
        ? '–'
        : (scored.reduce((a, b) => a + b) / scored.length).round().toString();
    final tag = [
      if (game.isDaily) tr.homeDailyTag,
      if (game.mode != GameMode.classic) game.mode.label,
    ].join(' · ');
    final tones = tonesOf(context);
    final dim = TextStyle(
      fontSize: captionSize,
      color: c.onSurface.withValues(alpha: dimAlpha),
    );
    const round = Radius.circular(radiusContainer);
    const inner = Radius.circular(4);
    return Material(
      color: tones.s1,
      borderRadius: BorderRadius.only(
        topLeft: first ? round : inner,
        topRight: first ? round : inner,
        bottomLeft: last ? round : inner,
        bottomRight: last ? round : inner,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            child: Row(
              children: [
                FlagBadge(language?.flag ?? '', size: 16),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tag.isEmpty
                            ? _date(game.at)
                            : '${_date(game.at)} · $tag',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      // the answer, and after it what the game earned
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              game.mode == GameMode.blitz
                                  ? tr.blitzSolvedCount(
                                      appState.history
                                          .foundAnswers(game)
                                          .length,
                                    )
                                  : game.answers.join(' '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: dim,
                            ),
                          ),
                          if (game.earned.isNotEmpty) ...[
                            const SizedBox(width: 5),
                            EarnedStrip(earnedFrom(game.earned)),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      [
                        game.won
                            // (a mode with no limit has no tries to name)
                            ? (game.mode.limited
                                  ? '${rows.length}/${game.tries}'
                                  : '${rows.length}')
                            : tr.homeMissed,
                        if (game.ms != null) formatElapsed(game.ms!),
                      ].join(' · '),
                      style: TextStyle(
                        fontSize: 13,
                        color: game.won ? c.onSurface : heartColor(c),
                      ),
                    ),
                    const SizedBox(height: 2),
                    // a game that is not scored has no skill to show: the tag
                    // takes its place
                    if (game.unscored)
                      Container(
                        key: ValueKey('unscored-${game.id}'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: tones.s2,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(tr.homeNotScored, style: dim),
                      )
                    else
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // a hint was used: a bulb before the skill
                          if (game.hinted) ...[
                            TablerIcon(
                              'bulb',
                              key: ValueKey('hinted-${game.id}'),
                              size: 13,
                              color: yellowOf(c),
                            ),
                            const SizedBox(width: 6),
                          ],
                          metricLine(
                            context,
                            tr.gameSkillValue(skill),
                            'skill',
                            style: dim,
                          ),
                        ],
                      ),
                  ],
                ),
                // a past game can be shared as a puzzle, hashed or with its guesses;
                // the daily is not shared, as anyone can open the app and play it
                if (!game.isDaily && game.mode != GameMode.blitz)
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: SharePuzzleButton(
                      key: ValueKey('share-${game.id}'),
                      compact: true,
                      (withGuesses) => Puzzle.hashed(
                        game.lang,
                        game.mode,
                        length: game.length,
                        tries: game.tries,
                        answers: game.answers,
                        draw: game.draw,
                        given: game.given,
                        guesses: withGuesses
                            ? [for (final r in rows) r.word]
                            : const [],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
