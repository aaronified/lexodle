import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'achievement_detail.dart';
import 'achievement_text.dart';
import 'l10n/tr.dart';
import 'motion.dart';

import 'language_picker.dart';
import 'lex.dart';
import 'lex_widgets.dart' show LexChip;
import 'main.dart';
import 'mode_wheel.dart' show modeIconName;
import 'modes.dart' show GameMode;
import 'own_letters.dart' show alphabetical;
import 'page_sheet.dart';
import 'sheet_language.dart';
import 'routes.dart';
import 'stats.dart' show MedalShare;
import 'stats_ui.dart' show LevelShares;
import 'store.dart';
import 'settings_button.dart';
import 'tonal.dart';
import 'ui.dart';
import 'ui_kit.dart';
import 'words.dart';

int achievementCount() => levelCount;

/// Achievements of one category beyond this many rows are laid out row by row
/// in the page's lazy list, not in one group.
const _longGroup = 30;

/// The achievements. Each language has its own (except the few that count
/// languages, and the mastery badges), so the page is about one language at a
/// time, with its flag on every one of its achievements; the ones that span
/// languages carry the flags of the languages they count. "All" shows every
/// language at once: each achievement wears the flag of every language played,
/// bright where it was earned there and dim where not, with the times, first and
/// latest days added up across them.
class AchievementsPage extends StatefulWidget {
  const AchievementsPage({super.key});

  @override
  State<AchievementsPage> createState() => _AchievementsPageState();
}

class _AchievementsPageState extends State<AchievementsPage> {
  String get _lang => sheetLanguage.selected;
  Map<String, Language> _langs = {};
  Medal? _medal;

  /// Whether the lex dropdown at the top of the list is open.
  bool _lexOpen = false;

  /// The sort of the list: one of [_sorts], or null for the page's own order.
  String? _sort;
  static const _sorts = ['closest', 'medal', 'a to z'];

  @override
  void initState() {
    super.initState();
    WordBank.languages().then((ls) {
      if (mounted) setState(() => _langs = {for (final l in ls) l.code: l});
    });
  }

  /// Played, won, and the win streak now and best, in [lang]'s games (every
  /// game when null).
  ({int played, int wins, int streak, int best}) _record(String? lang) {
    var played = 0, wins = 0, streak = 0, best = 0;
    for (final g in appState.history.scoredGames) {
      if (lang != null && g.lang != lang) continue;
      played++;
      if (g.won) {
        wins++;
        streak++;
        if (streak > best) best = streak;
      } else {
        streak = 0;
      }
    }
    return (played: played, wins: wins, streak: streak, best: best);
  }

  /// Every language's achievements added up: the times, the days (in order), and
  /// for a global one (which no language owns) its own state.
  Map<String, AchState> _merged(List<String> codes) {
    final out = <String, AchState>{};
    for (final a in achievements) {
      if (a.global) {
        final st = appState.achOf(
          codes.isEmpty ? appState.lang : codes.first,
        )[a.id];
        if (st != null) out[a.id] = st;
        continue;
      }
      // the furthest level of any language, with the days it was reached
      AchState? best;
      for (final l in codes) {
        final st = appState.achOf(l)[a.id];
        if (st != null && st.times > (best?.times ?? 0)) best = st;
      }
      if (best != null) {
        out[a.id] = AchState(
          times: best.times,
          dates: List.of(best.dates),
          hits: List.of(best.hits),
          cycle: best.cycle,
          rounds: best.rounds,
        );
      }
    }
    return out;
  }

  /// The sections of the list, in order.
  static const _sections = [
    'general',
    'milestones',
    'duo',
    'quartet',
    'relay race',
    'lockdown',
    'rescue',
    'liar',
    'blind',
    'equations',
    'mastermind',
    'blitz',
    'geography',
    'streaks',
    'one time',
  ];

  /// The section [a] is listed in: the mode it is about, else its kind.
  static String _sectionOf(Achievement a) {
    if (a.separate) return 'streaks';
    // a single level that pays its own lex: done once, and hard
    if (a.count == 1 && a.levels.first.lex != null) return 'one time';
    final mode = a.tag;
    if (mode != null) {
      return switch (mode) {
        GameMode.quartet => 'quartet',
        GameMode.relay => 'relay race',
        GameMode.lockdown => 'lockdown',
        GameMode.blind => 'blind',
        GameMode.equations => 'equations',
        GameMode.mastermind => 'mastermind',
        GameMode.themed => 'geography',
        GameMode.duo => 'duo',
        GameMode.liar => 'liar',
        GameMode.blitz => 'blitz',
        GameMode.rescue => 'rescue',
        _ => 'general',
      };
    }
    return const {
          'lengths',
          'langs',
          'mastered',
          'completed',
          'fullSet',
          'dailies',
          'doubles',
          'modesWon',
          'dailyDay',
          'dailyFullDays',
          'stylesWorn',
          'collected',
          'saved',
          'noted',
        }.contains(a.metric)
        ? 'milestones'
        : 'general';
  }

  /// What is listed, by section (each keeps its own order), under the medal
  /// filter: every achievement with a level of that medal earned, whatever its
  /// top level, so the list matches the count on the filter. Under a sort, in
  /// that order instead, whatever the section.
  List<Achievement> _shown(
    Map<String, AchState> mine, {
    int languages = 0,
    int words = 0,
  }) {
    final list = [
      for (final a in achievements)
        if (_medal == null || _earnedMedal(mine, a, _medal!)) a,
    ];
    final sort = _sort;
    if (sort != null) {
      return sortAchievements(
        list,
        mine,
        sort,
        languages: languages,
        words: words,
      );
    }
    // a stable sort: within a section the order is the one they are defined in
    return [
      for (final sec in _sections)
        for (final a in list)
          if (_sectionOf(a) == sec) a,
    ];
  }

  /// Whether a level of medal [m] of [a] is earned (at that level or above).
  bool _earnedMedal(Map<String, AchState> mine, Achievement a, Medal m) {
    final n = (mine[a.id]?.times ?? 0).clamp(0, a.count);
    for (var i = 0; i < n; i++) {
      if (a.levels[i].medal == m) return true;
    }
    return false;
  }

  /// The levels earned, in every round's count.
  int _earned(Map<String, AchState> mine) =>
      achievements.fold(0, (n, a) => n + (mine[a.id]?.times ?? 0));

  /// A section's name as shown; [_sections] holds what they are sorted by.
  static String _sectionLabel(String section) => switch (section) {
    'general' => tr.achSectionGeneral,
    'milestones' => tr.achSectionMilestones,
    'quartet' => GameMode.quartet.label,
    'relay race' => GameMode.relay.label,
    'lockdown' => GameMode.lockdown.label,
    'blind' => GameMode.blind.label,
    'equations' => GameMode.equations.label,
    'mastermind' => GameMode.mastermind.label,
    'geography' => GameMode.themed.label,
    'duo' => GameMode.duo.label,
    'liar' => GameMode.liar.label,
    'blitz' => GameMode.blitz.label,
    'rescue' => GameMode.rescue.label,
    'streaks' => tr.achSectionStreaks,
    'one time' => tr.achSectionOneTime,
    _ => section,
  };

  /// How many levels of medal [m] (every medal when null) are earned.
  int _earnedAt(Map<String, AchState> mine, Medal? m) {
    var n = 0;
    for (final a in achievements) {
      final t = (mine[a.id]?.times ?? 0).clamp(0, a.count);
      for (var i = 0; i < t; i++) {
        if (m == null || a.levels[i].medal == m) n++;
      }
    }
    return n;
  }

  @override
  Widget build(BuildContext context) {
    return SheetLanguageScope(
      child: ListenableBuilder(
        listenable: Listenable.merge([
          appState,
          sheetLanguage,
          socialStats,
          players,
        ]),
        builder: (context, _) {
          final all = _lang == allLanguages;
          unawaited(socialStats.loadMedals(all ? null : _lang));
          final codes = appState.playedLanguages.toList()..sort();
          final s = _record(all ? null : _lang);
          final mine = all ? _merged(codes) : appState.achOf(_lang);
          final won = appState.stats.langsWon.toList()..sort();
          final learned = {
            for (final e in appState.learnLog.events) e.language,
          }.toList()..sort();
          final shown = _shown(
            mine,
            languages: _langs.length,
            words: all ? 0 : appState.wordsOf(_lang),
          );
          return PageSheet(
            title: tr.achTitle,
            trailing: [
              if (appState.lexUnlocked)
                InkResponse(
                  key: const ValueKey('lex-chip'),
                  onTap: () => setState(() => _lexOpen = !_lexOpen),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    child: Center(child: LexChip(appState.lexBalance)),
                  ),
                ),
              IconButton(
                key: const ValueKey('achievement-history'),
                tooltip: tr.achLog,
                icon: TablerIcon(
                  'clock',
                  size: 22,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
                onPressed: () => Navigator.of(context).push(
                  AppPageRoute<void>(
                    builder: (_) => _HistoryPage(
                      () => _lang == allLanguages
                          ? _merged(appState.playedLanguages.toList()..sort())
                          : appState.achOf(_lang),
                    ),
                  ),
                ),
              ),
            ],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) => ListView(
                      padding: const EdgeInsets.fromLTRB(
                        pageMargin,
                        0,
                        pageMargin,
                        32,
                      ),
                      children: [
                        if (appState.lexUnlocked && _lexOpen) ...[
                          const _LexDrop(),
                          const SizedBox(height: 16),
                        ],
                        TonalCard(
                          child: StatsStrip([
                            ('${s.played}', tr.achPlayed, null),
                            ('${s.wins}', tr.achWon, null),
                            ('${s.streak}', tr.achWinStreak, null),
                            ('${s.best}', tr.achBestRun, null),
                          ]),
                        ),
                        _Recent(mine, DateTime.now(), all ? null : _lang),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(2, 20, 2, 8),
                          child: Caption(
                            all
                                ? tr.achLevelsAny(_earned(mine), levelCount)
                                : tr.achLevelsIn(
                                    _earned(mine),
                                    levelCount,
                                    _lang,
                                  ),
                          ),
                        ),
                        ChoiceSlider<Medal?>(
                          id: 'achievements-medal',
                          compact: true,
                          selected: _medal,
                          onChanged: (m) => setState(() => _medal = m),
                          items: [
                            ChoiceItem<Medal?>(
                              value: null,
                              label: tr.achAll(
                                _earnedAt(mine, null),
                                levelCount,
                              ),
                            ),
                            for (final m in Medal.values)
                              ChoiceItem<Medal?>(
                                value: m,
                                label:
                                    '${m.label} ${_earnedAt(mine, m)}/'
                                    '${achievements.length}',
                              ),
                          ],
                        ),
                        // each sort pill carries 6 of clear space above and
                        // below in its touch area, taken from the gaps here
                        // and under the row
                        const SizedBox(height: 12 - _SortPill.pad),
                        Wrap(
                          spacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Caption(tr.achSort),
                            for (final o in _sorts)
                              _SortPill(
                                o,
                                label: switch (o) {
                                  'closest' => tr.achSortClosest,
                                  'medal' => tr.achSortMedal,
                                  _ => tr.achSortName,
                                },
                                on: _sort == o,
                                onTap: () => setState(
                                  () => _sort = _sort == o ? null : o,
                                ),
                              ),
                          ],
                        ),
                        // a short list keeps the height of the screen, so the
                        // slider does not move when a medal lists few or none
                        if (shown.length > _longGroup)
                          ..._list(
                            context,
                            shown,
                            mine,
                            all: all,
                            codes: codes,
                            learned: learned,
                            won: won,
                            lazy: true,
                          )
                        else
                          ConstrainedBox(
                            key: const ValueKey('achievements-list'),
                            constraints: BoxConstraints(
                              minHeight: box.maxHeight,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (shown.isEmpty)
                                  Padding(
                                    key: const ValueKey('achievements-none'),
                                    padding: const EdgeInsets.only(
                                      top: 24 - _SortPill.pad,
                                    ),
                                    child: Caption(tr.achNoneAtLevel),
                                  ),
                                ..._list(
                                  context,
                                  shown,
                                  mine,
                                  all: all,
                                  codes: codes,
                                  learned: learned,
                                  won: won,
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// The list under the sort and the medal filter: a [SectionLabel] for each
  /// category, with its rows in one [GroupedList]. A sort lists them all as one
  /// group, without labels. When [lazy] (the list is a long one, in the page's
  /// own lazy list), every group is laid out row by row with the same look,
  /// and a row is only made when the list comes to it.
  List<Widget> _list(
    BuildContext context,
    List<Achievement> shown,
    Map<String, AchState> mine, {
    required bool all,
    required List<String> codes,
    required List<String> learned,
    required List<String> won,
    bool lazy = false,
  }) {
    final groups = <String, List<Achievement>>{};
    for (final a in shown) {
      (groups[_sort == null ? _sectionOf(a) : ''] ??= []).add(a);
    }
    // the list opens right under the sort pills, whose touch area already
    // gives [_SortPill.pad] of the gap (an empty list's note is there instead)
    final under = shown.isEmpty ? 0.0 : _SortPill.pad;
    // a sort has no section label to open the list: its own gap instead
    final out = <Widget>[if (_sort != null) SizedBox(height: 16 - under)];
    final languages = _langs.length;
    final words = all ? 0 : appState.wordsOf(_lang);
    final have = socialStats.medals(all ? null : _lang);
    GroupRow row(Achievement a) => _achievementRow(
      context,
      a,
      mine[a.id] ?? AchState(),
      // under a medal filter the row shows the level of that medal (#419)
      filter: _medal,
      languages: languages,
      words: words,
      // one language's own wears its flag; one that counts languages
      // wears theirs
      badges: a.learn
          ? learned
          : a.global
          ? won
          : all
          ? codes
          : [_lang],
      // "all": the languages it is not yet earned in are dim
      dimmed: all && !a.global
          ? {
              for (final l in codes)
                if ((appState.achOf(l)[a.id]?.times ?? 0) == 0) l,
            }
          : const {},
      // progress is a language's own
      showBar: !(all && !a.global),
      have: have,
    );
    for (final e in groups.entries) {
      if (_sort == null) {
        out.add(
          SectionLabel(
            _sectionLabel(e.key),
            top: out.isEmpty ? 28 - under : null,
          ),
        );
      }
      if (!lazy) {
        out.add(GroupedList(rows: [for (final a in e.value) row(a)]));
        continue;
      }
      const outer = Radius.circular(radiusContainer);
      const inner = Radius.circular(4);
      final n = e.value.length;
      for (final (i, a) in e.value.indexed) {
        if (i > 0) out.add(const SizedBox(height: 2));
        out.add(
          _LongRow(
            key: ValueKey('${a.id}-long'),
            () => row(a),
            radius: BorderRadius.only(
              topLeft: i == 0 ? outer : inner,
              topRight: i == 0 ? outer : inner,
              bottomLeft: i == n - 1 ? outer : inner,
              bottomRight: i == n - 1 ? outer : inner,
            ),
          ),
        );
      }
    }
    return out;
  }
}

/// [list] in the order of [sort] ('closest', 'medal' or 'a to z'). Ties keep
/// the order of [list].
List<Achievement> sortAchievements(
  List<Achievement> list,
  Map<String, AchState> mine,
  String sort, {
  int languages = 0,
  int words = 0,
}) {
  int done(Achievement a) => (mine[a.id]?.times ?? 0).clamp(0, a.count);
  // how far the next level is: maxed ones last, ones with no count at 0
  double ratio(Achievement a) {
    final d = done(a);
    if (d >= a.count && !a.cycles) return -1;
    if (!a.numbered) return 0;
    final next = a.cycles ? (mine[a.id]?.cycle ?? 0).clamp(0, a.count - 1) : d;
    final t = a.targetAt(next, languages: languages, words: words);
    return t <= 0 ? 0 : ((mine[a.id]?.value ?? 0) / t).clamp(0.0, 1.0);
  }

  int medal(Achievement a) {
    final d = done(a);
    return d == 0 ? -1 : a.levels[d - 1].medal.index;
  }

  final order = {for (final (i, a) in list.indexed) a.id: i};
  return List.of(list)..sort((x, y) {
    final c = switch (sort) {
      'closest' => ratio(y).compareTo(ratio(x)),
      'medal' => medal(y).compareTo(medal(x)),
      'a to z' => _byName(x.family).compareTo(_byName(y.family)),
      _ => 0,
    };
    return c != 0 ? c : order[x.id]!.compareTo(order[y.id]!);
  });
}

/// [name] as "a to z" orders it: an accented letter sorts with its plain one,
/// not after z.
String _byName(String name) {
  var s = name.toLowerCase();
  const accents = {
    'a': 'áàâä',
    'c': 'ç',
    'e': 'éèêë',
    'i': 'íîï',
    'n': 'ñ',
    'o': 'óôö',
    'u': 'úùûü',
  };
  for (final e in accents.entries) {
    s = s.replaceAll(RegExp('[${e.value}]'), e.key);
  }
  return alphabetical(s);
}

/// The highest of the [done] levels of [a] that carries [medal], or null.
int? _topLevelOf(Achievement a, int done, Medal? medal) {
  for (var i = done - 1; i >= 0; i--) {
    if (a.levels[i].medal == medal) return i;
  }
  return null;
}

/// How long ago [day] ('yyyy-mm-dd') was from [now]: today, yesterday, or N
/// days ago, as shown.
String daysAgo(String day, DateTime now) {
  final d = DateTime.tryParse(day);
  if (d == null) return day;
  final n = DateTime(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime(d.year, d.month, d.day)).inDays;
  if (n <= 0) return tr.achToday;
  return n == 1 ? tr.achYesterday : tr.achDaysAgo(n);
}

/// The three achievements earned most recently, each with its icon in the
/// medal of the level reached; nothing when none is earned yet.
class _Recent extends StatelessWidget {
  const _Recent(this.mine, this.now, this.lang);
  final Map<String, AchState> mine;
  final DateTime now;

  /// The language shown, or null for all of them.
  final String? lang;

  /// What [a] (at the level [level]) paid on [day]: its lex when the ledger
  /// holds that payout, 0 when the achievement paid that day at another level
  /// (the daily payout was already given), null when nothing is known.
  int? _paid(Achievement a, int level, String day) {
    if (!appState.lexUnlocked) return null;
    int? other, mine;
    String? from; // one language's parts are summed, never two languages'
    for (final e in appState.lex.ledger) {
      final carried = e.why == 'carry:${a.id}:$level';
      if (!carried && !e.why.startsWith('earn:${a.id}:')) continue;
      if (lang != null && e.lang != lang) continue;
      if (_dayOf(e.at) != day) continue;
      // (a full balance can have it paid in parts over a day)
      if (carried || e.why == 'earn:${a.id}:$level') {
        if (e.lang != (from ??= e.lang)) continue;
        mine = (mine ?? 0) + e.delta;
      } else {
        other = 0;
      }
    }
    return mine ?? other;
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final rows = [
      for (final a in achievements)
        if ((mine[a.id]?.times ?? 0) > 0 && mine[a.id]!.latest != null)
          (a, mine[a.id]!),
    ];
    // newest first; the days are sorted text, ties keep the page's order
    final order = {for (final (i, r) in rows.indexed) r.$1.id: i};
    rows.sort((x, y) {
      final d = y.$2.latest!.compareTo(x.$2.latest!);
      return d != 0 ? d : order[x.$1.id]!.compareTo(order[y.$1.id]!);
    });
    if (rows.isEmpty) return const SizedBox.shrink();
    final items = <GroupRow>[];
    for (final (a, st) in rows.take(3)) {
      final lvl = a.atLevel(st.times.clamp(1, a.count) - 1);
      final color = medalColor(c, lvl.medal);
      final paid = _paid(a, lvl.level, st.latest!);
      // at large text the lex and the date go under the title, not beside it
      final bigText = MediaQuery.textScalerOf(context).scale(10) > 10;
      final meta = Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (paid != null) ...[
            // (nothing paid here: the level's lex, as history, for the day it was paid)
            LexChip(
              paid > 0 ? paid : lexValue(lvl),
              past: true,
              key: paid > 0
                  ? ValueKey('recent-lex-${a.id}')
                  : ValueKey('recent-paid-${a.id}'),
            ),
            const SizedBox(height: 4),
          ],
          Caption(
            daysAgo(st.latest!, now),
            key: ValueKey('recent-when-${a.id}'),
          ),
        ],
      );
      items.add(
        GroupRow(
          key: ValueKey('recent-${a.id}'),
          leading: TonalTile(lvl.icon, big: true, color: color),
          // the medal of the level reached, after the title, in its colour
          title: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: lvl.family),
                TextSpan(
                  text: ' ${lvl.medal.label}',
                  style: TextStyle(
                    fontSize: captionSize,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
          subtitle: Text(lvl.description),
          chevron: false,
          below: bigText
              ? Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: DefaultTextStyle.merge(
                      style: TextStyle(fontSize: 13, color: c.onSurfaceVariant),
                      child: meta,
                    ),
                  ),
                )
              : null,
          trailing: bigText ? null : meta,
        ),
      );
    }
    return Column(
      key: const ValueKey('recent'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel(tr.achRecent),
        GroupedList(rows: items),
      ],
    );
  }
}

/// The local day of a ledger time, as the achievements keep their days.
String _dayOf(int at) {
  final d = DateTime.fromMillisecondsSinceEpoch(at);
  String t(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${t(d.month)}-${t(d.day)}';
}

/// The lifetime lex earned: the positive earnings and the starting grant in the
/// ledger. The ledger keeps the last [lexLedgerCap] lines, so past that the
/// total is only what it still holds.
int lexEarnedTotal(Lex lex) {
  var n = 0;
  for (final e in lex.ledger) {
    if (e.delta > 0 &&
        (e.why.startsWith('earn:') ||
            e.why.startsWith('carry:') ||
            e.why == 'grant')) {
      n += e.delta;
    }
  }
  return n;
}

/// The dropdown under the lex chip: the total earned and the rule.
class _LexDrop extends StatelessWidget {
  const _LexDrop();

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final sub = TextStyle(fontSize: 13, color: c.onSurfaceVariant, height: 1.5);
    return Container(
      key: const ValueKey('lex-drop'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tonesOf(context).s1,
        borderRadius: BorderRadius.circular(radiusContainer),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr.achEarnedTotal,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              LexChip(lexEarnedTotal(appState.lex)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            tr.achLexRule(
              medalValue(Medal.bronze),
              medalValue(Medal.silver),
              medalValue(Medal.gold),
              medalValue(Medal.platinum),
            ),
            style: sub,
          ),
          const SizedBox(height: 6),
          Text(tr.achLexOnce, style: sub),
        ],
      ),
    );
  }
}

/// One sort option of the list: a tonal pill, 36 high, its name in bold on the
/// green when it is the sort in use. Its touch area is 48 high, [pad] beyond
/// the pill above and below.
class _SortPill extends StatelessWidget {
  const _SortPill(
    this.sort, {
    required this.label,
    required this.on,
    required this.onTap,
  });

  /// The sort it picks, which its keys are made of; [label] is what it says.
  final String sort;
  final String label;
  final bool on;
  final VoidCallback onTap;

  static const pad = 6.0;

  @override
  Widget build(BuildContext context) => GestureDetector(
    key: ValueKey('sort-area-$sort'),
    behavior: HitTestBehavior.opaque,
    // the pill inside says it is a button
    excludeFromSemantics: true,
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: pad),
      child: _pill(context),
    ),
  );

  Widget _pill(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Material(
      color: on ? c.secondaryContainer : tonesOf(context).s1,
      shape: const StadiumBorder(),
      child: InkWell(
        key: ValueKey('sort-$sort'),
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: SizedBox(
          height: 36,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Center(
              widthFactor: 1,
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: on ? FontWeight.w700 : null,
                  color: on ? c.onSecondaryContainer : c.onSurface,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// An achievement's name, drawn a little smaller where its longest word would
/// not fit the line, so no word is broken in the middle.
class _WholeWords extends StatelessWidget {
  const _WholeWords(this.text, {super.key, required this.id});

  final String text;
  final String id;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      const bold = TextStyle(fontWeight: FontWeight.bold);
      // (no space between the letters once it shrinks: the scaler leaves that
      // space as it is, so the word would still not fit)
      const tight = TextStyle(fontWeight: FontWeight.bold, letterSpacing: 0);
      final scaler = MediaQuery.textScalerOf(context);
      double longest(TextStyle style) {
        var width = 0.0;
        for (final word in text.split(' ')) {
          final painter = TextPainter(
            text: TextSpan(
              text: word,
              style: DefaultTextStyle.of(context).style.merge(style),
            ),
            textDirection: Directionality.of(context),
            textScaler: scaler,
          )..layout();
          width = max(width, painter.width);
          painter.dispose();
        }
        // (half a pixel to spare for rounding)
        return width + .5;
      }

      final fits = longest(bold) <= box.maxWidth;
      final fit = fits ? 1.0 : min(1.0, box.maxWidth / longest(tight));
      return Text(
        text,
        key: ValueKey('name-$id'),
        style: fits ? bold : tight,
        textScaler: fits ? null : TextScaler.linear(scaler.scale(1) * fit),
      );
    },
  );
}

/// One achievement's row of the list: a big tile with its icon in the medal of
/// the highest level earned, its family's name and "next:" with the medal of the
/// next level, what the
/// next level asks, a dot for each level, a bar towards the next, and the count
/// and the day of the last. A locked one (nothing earned) is drawn at 55%. A tap
/// lists every level.
///
/// Under a medal [filter] (issue #419) the row shows the highest level earned of
/// that medal instead of the next one: its medal, what it asked and the day it
/// was earned, with no bar towards the next.
GroupRow _achievementRow(
  BuildContext context,
  Achievement a,
  AchState st, {
  Medal? filter,
  required int languages,
  required int words,
  required List<String> badges,
  required Set<String> dimmed,
  required bool showBar,
  MedalShare? have,
}) {
  final c = Theme.of(context).colorScheme;
  final tones = tonesOf(context);
  final done = st.times.clamp(0, a.count);
  // one that counts up starts a new round once done, and counts the rounds
  final complete = done >= a.count && !a.cycles;
  // what it asks next (or, once complete, its top level)
  final next = a.atLevel(
    a.cycles
        ? st.cycle.clamp(0, a.count - 1)
        : (done >= a.count ? a.count - 1 : done),
  );
  final top = done == 0 ? null : a.atLevel(done - 1);
  // under a medal filter: the highest level earned of that medal, if any
  final shownAt = _topLevelOf(a, done, filter);
  final countAt = shownAt ?? done - 1;
  final shown = shownAt == null ? null : a.atLevel(shownAt);
  final head = shown ?? next;
  final medal = medalColor(c, head.medal);
  final earnedColor = top == null ? null : medalColor(c, (shown ?? top).medal);
  final shownDate = shownAt != null && shownAt < st.dates.length
      ? st.dates[shownAt]
      : null;
  final ghost = c.onSurface.withValues(alpha: .22);
  final locked = done == 0;
  Widget dim(Widget w) => locked ? Opacity(opacity: .55, child: w) : w;

  // a tap lists every level: its name, what it asks, and when it was earned
  void tap() => showAchievementDetail(context, a, st, have: have);
  final target = a.targetAt(next.level, languages: languages, words: words);

  Widget pip(int i) => Container(
    key: ValueKey('level-${a.id}-$i'),
    width: 8,
    height: 8,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: i < done ? c.onSurface : tones.s3,
    ),
  );
  // who else has it is of each level: under its dot (or its icon)
  final counted =
      have != null && (have.players != null || socialStats.hasFriends);
  Widget pips() => counted
      ? LevelShares(
          a,
          have,
          key: ValueKey('levels-${a.id}'),
          levels: [for (var i = 0; i < a.count; i++) pip(i)],
        )
      : Row(
          key: ValueKey('levels-${a.id}'),
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [for (var i = 0; i < a.count; i++) pip(i)],
        );

  // a streak shows an icon for each of its levels instead
  Widget streakIcon(int i) => Column(
    children: [
      TablerIcon(
        a.atLevel(i).icon,
        key: ValueKey('streak-icon-${a.id}-$i'),
        size: 34,
        color: i < done ? medalColor(c, a.levels[i].medal) : ghost,
      ),
      Text(
        '${a.levels[i].target}',
        style: TextStyle(
          fontSize: captionSize,
          color: c.onSurface.withValues(alpha: dimAlpha),
        ),
      ),
    ],
  );
  Widget streakIcons() => counted
      ? LevelShares(
          a,
          have,
          key: ValueKey('streak-icons-${a.id}'),
          levels: [for (var i = 0; i < a.count; i++) streakIcon(i)],
        )
      : Row(
          key: ValueKey('streak-icons-${a.id}'),
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < a.count; i++)
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: streakIcon(i),
              ),
          ],
        );

  // at large text the count and date go under the card, so the name keeps the
  // width its words need
  final bigText = MediaQuery.textScalerOf(context).scale(10) > 10;
  // the medal and the mode's icon go under the name where they do not fit
  // beside it
  final title = Wrap(
    spacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      // the family's name; the medal after it is that of the requirement below
      _WholeWords(a.family, key: ValueKey('fit-${a.id}'), id: a.id),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              // a level still to earn is said to be the next one
              shown != null || complete
                  ? head.medal.label
                  : tr.achNext(head.medal.label),
              key: ValueKey('medal-${a.id}'),
              style: TextStyle(
                fontSize: captionSize,
                fontWeight: FontWeight.w700,
                color: medal,
              ),
            ),
            if (a.tag != null || a.tagIcon != null) ...[
              const SizedBox(width: 6),
              TablerIcon(
                a.tagIcon ?? modeIconName(a.tag!),
                size: 13,
                color: c.onSurface.withValues(alpha: dimAlpha),
              ),
            ],
          ],
        ),
      ),
    ],
  );

  final showingBar = a.numbered && showBar && !complete && shown == null;
  final below = Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      const SizedBox(height: 4),
      Caption(
        a.count == 1
            ? tr.achPays(lexValueAt(a, 0))
            : tr.achPlatinumPays(lexValueAt(a, a.count - 1)),
        key: ValueKey('payout-${a.id}'),
      ),
      if (a.separate) ...[
        const SizedBox(height: 6),
        streakIcons(),
      ] else ...[
        const SizedBox(height: 6),
        pips(),
      ],
      if (showingBar) ...[
        const SizedBox(height: 6),
        _LevelBar(progress: st.value.toInt(), target: target, color: medal),
      ],
      if (badges.isNotEmpty) ...[
        const SizedBox(height: 6),
        Wrap(
          key: ValueKey('badges-${a.id}'),
          spacing: 3,
          runSpacing: 3,
          children: [
            for (final code in badges)
              Opacity(
                key: ValueKey('badge-${a.id}-$code'),
                opacity: dimmed.contains(code) ? .3 : 1,
                child: languageBadge(code, size: 11),
              ),
          ],
        ),
      ],
    ],
  );

  final right = done == 0
      ? null
      : Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              // in words: levels earned, and how often the top one was done
              tr.achRowLevels(done, a.count),
              key: ValueKey('count-${a.id}'),
              style: TextStyle(fontWeight: FontWeight.bold, color: earnedColor),
            ),
            // done again: the games that did what the top level asks
            if (countAt >= 0 &&
                countAt < st.hits.length &&
                st.hits[countAt] >= 1)
              Text(
                tr.achDoneTimes(st.hits[countAt]),
                key: ValueKey('times-${a.id}'),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: earnedColor,
                ),
              ),
            Caption(shown != null ? (shownDate ?? '') : (st.latest ?? '')),
          ],
        );

  return GroupRow(
    key: ValueKey('${a.id}-row'),
    onTap: tap,
    chevron: false,
    leading: dim(TonalTile(a.icon, big: true, color: earnedColor ?? medal)),
    title: dim(title),
    subtitle: dim(Text(head.description)),
    below: dim(
      bigText && right != null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                below,
                const SizedBox(height: 6),
                DefaultTextStyle.merge(
                  style: TextStyle(fontSize: 13, color: c.onSurfaceVariant),
                  child: right,
                ),
              ],
            )
          : below,
    ),
    trailing: bigText ? null : right,
  );
}

/// Language by language: how far each language is from mastery. It is a page
/// of its own ([Routes.mastery]), opened from the language mastery achievement.
class MasteryPage extends StatelessWidget {
  const MasteryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr.achMasteryTitle),
        actions: [const SettingsButton()],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: ListenableBuilder(
            listenable: appState,
            builder: (context, _) {
              final mastery = appState.stats.mastery;
              return FutureBuilder<List<Language>>(
                future: WordBank.languages(),
                builder: (context, snap) {
                  final langs = snap.data ?? const <Language>[];
                  final done = langs
                      .where(
                        (l) =>
                            masteryWon(l, mastery[l.code]) >= masteryTarget(l),
                      )
                      .length;
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(
                      pageMargin,
                      pageTopGap,
                      pageMargin,
                      32,
                    ),
                    children: [
                      Caption(tr.achMasteryCount(done, langs.length)),
                      const SizedBox(height: 8),
                      Text(
                        tr.achMasteryRule,
                        style: const TextStyle(
                          fontSize: captionSize,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 14),
                      for (final l in langs)
                        _MasteryRow(l, masteryWon(l, mastery[l.code])),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

/// One language's mastery: how many of its settings have been won at.
class _MasteryRow extends StatelessWidget {
  const _MasteryRow(this.language, this.won);
  final Language language;
  final int won;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final target = masteryTarget(language);
    final done = won >= target;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          FlagBadge(language.flag),
          const SizedBox(width: 10),
          SizedBox(
            width: 130,
            child: Text(
              language.name.toLowerCase(),
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: done ? FontWeight.bold : FontWeight.normal,
                color: done ? c.primary : c.onSurface,
              ),
            ),
          ),
          Expanded(
            child: _Bar(progress: won, target: target),
          ),
        ],
      ),
    );
  }
}

/// Progress towards the next earning. It starts again from 0 each time.
class _Bar extends StatelessWidget {
  const _Bar({required this.progress, required this.target});
  final int progress;
  final int target;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final frac = (progress / target).clamp(0.0, 1.0);
    return Row(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => Stack(
              children: [
                Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: c.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Container(
                  key: const ValueKey('bar-fill'),
                  height: 4,
                  width: box.maxWidth * frac,
                  decoration: BoxDecoration(
                    color: c.primary,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          '$progress/$target',
          style: TextStyle(
            fontSize: captionSize,
            color: c.onSurface.withValues(alpha: dimAlpha),
          ),
        ),
      ],
    );
  }
}

/// A progress bar of a row: 6 high on the tone three above the page, filled in
/// the medal of the next level, with the fraction beside it.
class _LevelBar extends StatelessWidget {
  const _LevelBar({
    required this.progress,
    required this.target,
    required this.color,
  });
  final int progress;
  final int target;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final frac = (progress / target).clamp(0.0, 1.0);
    return Row(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => Stack(
              children: [
                Container(
                  height: 6,
                  decoration: BoxDecoration(
                    color: tonesOf(context).s3,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                Container(
                  key: const ValueKey('bar-fill'),
                  height: 6,
                  width: box.maxWidth * frac,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          '$progress/$target',
          style: TextStyle(fontSize: captionSize, color: c.onSurfaceVariant),
        ),
      ],
    );
  }
}

/// A row of a long list: the look of a [GroupedList] row (the tonal surface at
/// its radius, the leading, the title, the line and the rest, the trailing),
/// laid out directly in the page's lazy list.
class _LongRow extends StatelessWidget {
  const _LongRow(this.make, {super.key, required this.radius});

  /// Makes the row: only when the list comes to it.
  final GroupRow Function() make;
  final BorderRadius radius;

  @override
  Widget build(BuildContext context) {
    final row = make();
    final c = Theme.of(context).colorScheme;
    final body = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Row(
          crossAxisAlignment: row.crossAxisStart
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.center,
          children: [
            if (row.leading != null) ...[
              row.leading!,
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  DefaultTextStyle.merge(
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      height: 1.3,
                    ),
                    child: row.title,
                  ),
                  if (row.subtitle != null)
                    DefaultTextStyle.merge(
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: c.onSurfaceVariant,
                      ),
                      child: row.subtitle!,
                    ),
                  if (row.below != null) row.below!,
                ],
              ),
            ),
            if (row.trailing != null) ...[
              const SizedBox(width: 8),
              DefaultTextStyle.merge(
                style: TextStyle(fontSize: 13, color: c.onSurfaceVariant),
                child: row.trailing!,
              ),
            ],
          ],
        ),
      ),
    );
    return Material(
      key: row.key,
      color: tonesOf(context).s1,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: row.onTap == null ? body : InkWell(onTap: row.onTap, child: body),
    );
  }
}

/// The page of the achievement log button: what was earned, and when.
class _HistoryPage extends StatelessWidget {
  const _HistoryPage(this.states);
  final Map<String, AchState> Function() states;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(tr.achLog), actions: [const SettingsButton()]),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: ListenableBuilder(
            listenable: appState,
            builder: (context, _) => ListView(
              padding: const EdgeInsets.fromLTRB(
                pageMargin,
                pageTopGap,
                pageMargin,
                32,
              ),
              children: [_History(c, states())],
            ),
          ),
        ),
      ),
    );
  }
}

/// When each earned achievement was first and last earned, and how many times.
class _History extends StatelessWidget {
  const _History(this.c, this.states);
  final ColorScheme c;
  final Map<String, AchState> states;

  @override
  Widget build(BuildContext context) {
    final rows = [
      for (final a in achievements)
        if ((states[a.id]?.times ?? 0) > 0) (a, states[a.id]!),
    ]..sort((x, y) => y.$2.latest!.compareTo(x.$2.latest!));

    if (rows.isEmpty) {
      return Text(
        tr.achNothingYet,
        style: TextStyle(
          fontSize: 13,
          color: c.onSurface.withValues(alpha: dimAlpha),
        ),
      );
    }

    final head = TextStyle(
      fontSize: captionSize,
      letterSpacing: .8,
      color: c.onSurface.withValues(alpha: dimAlpha),
    );
    const cell = TextStyle(fontSize: captionSize);
    Widget pad(Widget w) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
      child: w,
    );
    // the number and date columns are as wide as their text, so no word breaks
    return Table(
      columnWidths: const {
        1: IntrinsicColumnWidth(),
        2: IntrinsicColumnWidth(),
        3: IntrinsicColumnWidth(),
      },
      children: [
        TableRow(
          children: [
            pad(Text(tr.achColName, style: head)),
            pad(Text(tr.achColTimes, style: head, textAlign: TextAlign.right)),
            pad(Text(tr.achColFirst, style: head, textAlign: TextAlign.right)),
            pad(Text(tr.achColLatest, style: head, textAlign: TextAlign.right)),
          ],
        ),
        for (final (a, st) in rows)
          TableRow(
            children: [
              // named for the highest level earned
              pad(
                Text(
                  a.atLevel(st.times.clamp(1, a.count) - 1).title,
                  style: cell,
                ),
              ),
              pad(Text('${st.times}', style: cell, textAlign: TextAlign.right)),
              pad(
                Text(st.first ?? '', style: cell, textAlign: TextAlign.right),
              ),
              pad(
                Text(st.latest ?? '', style: cell, textAlign: TextAlign.right),
              ),
            ],
          ),
      ],
    );
  }
}
