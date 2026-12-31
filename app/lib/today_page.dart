import 'dart:async';

import 'package:flutter/material.dart';

import 'motion.dart';

import 'app_log.dart';
import 'choose_dailies_sheet.dart';
import 'clock.dart';
import 'daily.dart';
import 'first_run/first_run_state.dart' show FirstRunSignals;
import 'first_run/mode_lesson_page.dart';
import 'friend_banner.dart';
import 'ladder.dart';
import 'open_review.dart' show dailyGamesOf;
import 'main.dart';
import 'mode_wheel.dart';
import 'modes.dart';
import 'packs.dart';
import 'routes.dart';
import 'today_done.dart';
import 'today_prefs.dart';
import 'tonal.dart';
import 'language_picker.dart';
import 'ui.dart';
import 'stats_ui.dart' show DoneBy;
import 'ui_kit.dart';
import 'l10n/tr.dart';

/// Where one chosen daily stands today.
enum _State { progress, fresh, solved, lost }

class _Row {
  const _Row(
    this.mode,
    this.state,
    this.tries,
    this.streak, [
    this.hinted = false,
    this.streakEnded = false,
    this.reignite,
  ]);
  final GameMode mode;
  final _State state;

  /// The guesses used so far (in progress) or taken (solved), when known.
  final int? tries;
  final int streak;

  /// The broken streak waiting to be reignited, while it is offered.
  final int? reignite;

  /// Whether the daily was done with a hint: a bulb before the flame.
  final bool hinted;

  /// Whether yesterday's daily of this mode was solved, so a miss today ends
  /// a streak (issue #411).
  final bool streakEnded;
}

/// The look of one daily: colours and words, for a row or a tile.
class _Look {
  const _Look({
    required this.fill,
    required this.mark,
    required this.iconName,
    required this.dim,
    required this.lost,
    required this.stateText,
    required this.flame,
    required this.verb,
  });
  final Color fill, mark, dim, flame;
  final String iconName, stateText, verb;
  final bool lost;

  Widget icon(double size) => TablerIcon(iconName, size: size, color: mark);
}

/// The hours and minutes left until the dailies change (midnight in India).
String _untilNext() {
  final now = dailyClock().toUtc().add(const Duration(hours: 5, minutes: 30));
  final left =
      const Duration(days: 1) -
      Duration(hours: now.hour, minutes: now.minute, seconds: now.second);
  final m = left.inMinutes + (left.inSeconds % 60 == 0 ? 0 : 1);
  return tr.homeHoursMinutes(m ~/ 60, m % 60);
}

/// The first of the player's dailies in [lang] not done on [today] (not
/// started, or in progress), in the order the today screen lists them, leaving
/// out [except]: where an end sheet's "next daily" goes (issue #308). Null
/// when none is left.
GameMode? nextDailyOf(String lang, String today, {GameMode? except}) {
  for (final r in TodayPage._rows(lang, today)) {
    if (r.mode == except) continue;
    if (r.state == _State.progress || r.state == _State.fresh) return r.mode;
  }
  return null;
}

/// Whether a daily is being opened: the clock may be asked first, and a second
/// tap while it is would push the same daily again, under the first, so back
/// on the finished one showed it once more (issue #383).
bool _openingDaily = false;

/// Opens the daily of [m] (null: the mode in view), asking the clock again if
/// it is stale; in place of the screen [context] is on when [replace]. A tap
/// while one is being opened does nothing.
Future<void> openDaily(
  BuildContext context,
  GameMode? m, {
  bool replace = false,
}) async {
  if (_openingDaily) return;
  _openingDaily = true;
  try {
    if (!TrustedClock.isFresh()) {
      await TrustedClock.sync(timeout: const Duration(milliseconds: 1500));
    }
    if (!context.mounted) return;
    final nav = Navigator.of(context);
    final pushed = replace
        ? nav.pushReplacementNamed(Routes.daily, arguments: m)
        : nav.pushNamed(Routes.daily, arguments: m);
    // the daily is on: the next tap (back on this screen) may open one again
    _openingDaily = false;
    await pushed;
  } catch (e) {
    appLog.w('today', 'could not open a daily: ${e.runtimeType}');
  } finally {
    _openingDaily = false;
  }
}

/// Opens [m]'s daily in place of the screen [context] is on (the game just
/// finished), asking the clock again if it is stale, as the today screen does.
Future<void> openNextDaily(BuildContext context, GameMode m) =>
    openDaily(context, m, replace: true);

/// The Today tab: the dailies the player chose, each named with its state in
/// words, the way into choosing them, and one bar with the next thing to do.
class TodayPage extends StatelessWidget {
  const TodayPage({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([appState, socialStats]),
    builder: _build,
  );

  static List<_Row> _rows(String lang, String today) {
    final modes = appState.dailiesOf(lang);
    final rows = [for (final m in modes) _rowOf(lang, today, m)];
    switch (appState.todaySort) {
      case TodaySort.status:
        // in progress first, then not started, then done or lost (stable)
        int rank(_Row r) => switch (r.state) {
          _State.progress => 0,
          _State.fresh => 1,
          _ => 2,
        };
        return _stable(rows, (a, b) => rank(a).compareTo(rank(b)));
      case TodaySort.mine:
        final order = orderModes(modes, appState.dailyOrder);
        return [for (final m in order) rows.firstWhere((r) => r.mode == m)];
      case TodaySort.name:
        return _stable(rows, (a, b) => a.mode.label.compareTo(b.mode.label));
      case TodaySort.streak:
        return _stable(rows, (a, b) => b.streak.compareTo(a.streak));
    }
  }

  /// [rows] sorted by [cmp], equal ones keeping their order.
  static List<_Row> _stable(List<_Row> rows, int Function(_Row, _Row) cmp) {
    final idx = {for (var i = 0; i < rows.length; i++) rows[i]: i};
    return [...rows]..sort((a, b) {
      final d = cmp(a, b);
      return d != 0 ? d : idx[a]!.compareTo(idx[b]!);
    });
  }

  /// Starts [m]'s daily: the route is told the mode, so the free play mode is
  /// left as it is, and the clock is asked again if it is stale.
  static Future<void> _play(BuildContext context, GameMode m) =>
      openDaily(context, m);

  static void _freePlay(BuildContext context) {
    try {
      Navigator.pushNamed(context, Routes.play);
    } catch (e) {
      appLog.w('today', 'could not start a free game: ${e.runtimeType}');
    }
  }

  static void _choose(BuildContext context) {
    try {
      showChooseDailies(context, play: (m) => _play(context, m));
    } catch (e) {
      appLog.w('today', 'could not open the choice: ${e.runtimeType}');
    }
  }

  Widget _build(BuildContext context, Widget? _) {
    final c = Theme.of(context).colorScheme;
    final lang = appState.lang;
    final today = dailyDate();
    final rows = _rows(lang, today);
    // (asked for each time the tab is drawn: it knows when that is too soon)
    if (appState.stepOpen('friends')) unawaited(socialStats.loadDay(lang));
    final done = rows.where((r) => r.state == _State.solved).length;
    final veteran = appState.lex.veteran;
    final canChoose = isOpen(GameMode.quartet, appState.level);
    final newPlayer = !veteran;
    final dim = c.onSurface.withValues(alpha: dimAlpha);

    final pending = rows.where(
      (r) => r.state != _State.solved && r.state != _State.lost,
    );
    final next = pending.isEmpty ? null : pending.first;

    final date = _date(today);
    // one 480 column, like words, learn and you; the tab bar is the shell's
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: LayoutBuilder(
          builder: (context, box) {
            // the tiles share the free height, but never less than they need to
            // read: with many dailies the list scrolls (128 holds the icon, the
            // name and the state line with room around them)
            final n = (rows.length + 1) ~/ 2;
            final free = box.maxHeight - 244 - 8 * (n - 1);
            final tileHeight = n == 0
                ? 128.0
                : (free / n).clamp(128.0, 148.0).toDouble();
            // the list scrolls under the top bar and under the free play
            // strip, which float over it
            final inset = MediaQuery.paddingOf(context).bottom;
            final list = ListView(
              key: const ValueKey('today-list'),
              padding: EdgeInsets.only(top: topBarInset, bottom: 104 + inset),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: pageMargin),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _WelcomeBack(),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tr.homeCountOf(done, rows.length),
                                  key: const ValueKey('today-count'),
                                  style: const TextStyle(
                                    fontSize: 28,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  tr.homeSolvedToday(rows.length),
                                  style: TextStyle(fontSize: 13, color: dim),
                                ),
                              ],
                            ),
                          ),
                          if (canChoose) ...[
                            _switch(context, [
                              _switchButton(
                                context,
                                key: const ValueKey('today-choose'),
                                icon: 'adjustments-horizontal',
                                label: tr.homeChooseSort,
                                selected: false,
                                onTap: () => _choose(context),
                              ),
                            ]),
                            const SizedBox(width: 8),
                          ],
                          _switch(context, [
                            _switchButton(
                              context,
                              key: const ValueKey('today-view-list'),
                              icon: 'list',
                              label: tr.homeList,
                              selected: !appState.todayTiles,
                              onTap: () => appState.setTodayTiles(false),
                            ),
                            _switchButton(
                              context,
                              key: const ValueKey('today-view-tiles'),
                              icon: 'layout-grid',
                              label: tr.homeTiles2,
                              selected: appState.todayTiles,
                              onTap: () => appState.setTodayTiles(true),
                            ),
                          ]),
                        ],
                      ),
                      const FriendBanner(),
                      // all done: today's words, above the list
                      if (next == null) ...[
                        const SizedBox(height: 16),
                        AllDoneCard(
                          key: const ValueKey('today-done-card'),
                          lang: lang,
                          words: _todaysWords(lang, today, rows),
                          nextIn: _untilNext(),
                        ),
                      ],
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(child: SectionLabel(tr.homeYourDailies)),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(2, 28, 2, 8),
                            child: Text(
                              date,
                              key: const ValueKey('today-date'),
                              style: TextStyle(
                                fontSize: captionSize,
                                letterSpacing: 1,
                                color: c.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (appState.todayTiles)
                        _tiles(context, rows, tileHeight)
                      else
                        GroupedList(
                          rows: [for (final r in rows) _groupRow(context, r)],
                        ),
                      if (newPlayer) ..._skipCard(context, lang),
                      if (newPlayer) ..._cards(context, lang),
                    ],
                  ),
                ),
              ],
            );
            return Stack(
              children: [
                Positioned.fill(child: list),
                const Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: TopBar(slider: LanguageBar(pill: true)),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: inset,
                  child: _bottomBar(context, c),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// The words of today's finished dailies, each with whether it was missed.
  /// Only words: a place or an equation has no meaning to show.
  static List<(String, bool)> _todaysWords(
    String lang,
    String today,
    List<_Row> rows,
  ) {
    final out = <(String, bool)>[];
    try {
      for (final r in rows) {
        // (nor the many words of a blitz run)
        if (r.mode == GameMode.themed ||
            r.mode == GameMode.blitz ||
            r.mode.isEquations) {
          continue;
        }
        final g = dailyGamesOf(appState.history, lang, r.mode)[today];
        if (g == null || !g.countsAsDaily) continue;
        // a lost quartet or relay still has the words that were solved
        final guessed = {
          for (final row in appState.history.guessesOf(g.id)) row.word,
        };
        for (final w in g.answers) {
          if (out.any((e) => e.$1 == w)) continue;
          out.add((w, !g.won && !guessed.contains(w)));
        }
      }
    } catch (e) {
      appLog.w('today', 'could not list the words: ${e.runtimeType}');
    }
    return out;
  }

  /// A group of flat icon buttons on one tonal fill, with no edge.
  Widget _switch(BuildContext context, List<Widget> buttons) {
    return Container(
      decoration: BoxDecoration(
        color: tonesOf(context).s1,
        borderRadius: BorderRadius.circular(radiusElement),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(mainAxisSize: MainAxisSize.min, children: buttons),
    );
  }

  Widget _switchButton(
    BuildContext context, {
    required Key key,
    required String icon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final c = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Tooltip(
        message: label,
        child: InkWell(
          key: key,
          onTap: () {
            try {
              onTap();
            } catch (e) {
              appLog.w('today', 'could not use $icon: ${e.runtimeType}');
            }
          },
          child: Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? tonesOf(context).s2 : null,
              borderRadius: BorderRadius.circular(radiusElement),
            ),
            child: TablerIcon(
              icon,
              size: 22,
              color: selected
                  ? c.onSurface
                  : c.onSurface.withValues(alpha: dimAlpha),
            ),
          ),
        ),
      ),
    );
  }

  /// The dailies as a two column grid of tiles, each [height] tall.
  Widget _tiles(BuildContext context, List<_Row> rows, double height) {
    return Column(
      children: [
        for (var i = 0; i < rows.length; i += 2)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
            child: SizedBox(
              height: height,
              child: Row(
                children: [
                  Expanded(child: _tile(context, rows[i])),
                  const SizedBox(width: 8),
                  Expanded(
                    child: i + 1 < rows.length
                        ? _tile(context, rows[i + 1])
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _tile(BuildContext context, _Row r) {
    final c = Theme.of(context).colorScheme;
    final look = _look(c, r);
    final m = r.mode;
    return InkWell(
      key: ValueKey('today-row-${m.name}'),
      onTap: () => _play(context, m),
      child: Container(
        padding: const EdgeInsets.all(12),
        clipBehavior: Clip.hardEdge,
        decoration: BoxDecoration(
          color: tonesOf(context).s1,
          borderRadius: BorderRadius.circular(radiusContainer),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: look.fill,
                    borderRadius: BorderRadius.circular(radiusElement),
                  ),
                  child: look.icon(22),
                ),
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Text(
                      '${look.verb} ›',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: captionSize, color: look.dim),
                    ),
                  ),
                ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  m.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  look.lost && r.streakEnded
                      ? tr.homeLostStreak(look.stateText)
                      : look.stateText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: captionSize,
                    color: look.lost ? heartColor(c) : look.dim,
                    fontWeight: look.lost ? FontWeight.w700 : null,
                  ),
                ),
                Row(
                  children: [
                    if (!look.lost) ...[
                      if (r.hinted) ...[
                        TablerIcon('bulb', size: 12, color: yellowOf(c)),
                        const SizedBox(width: 6),
                      ],
                      TablerIcon('flame', size: 12, color: look.flame),
                      Text(
                        ' ${r.streak}',
                        style: TextStyle(
                          fontSize: captionSize,
                          color: look.flame,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: DoneBy(m),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// The colours and words of one daily's state, shared by row and tile.
  static _Look _look(ColorScheme c, _Row r) {
    final dim = c.onSurface.withValues(alpha: dimAlpha);
    final m = r.mode;
    final yellow = yellowOf(c);
    final (Color fill, Color mark) = switch (r.state) {
      _State.solved => (c.secondary, c.onSecondary),
      _State.progress => (yellow, onColor(c, yellow)),
      _State.lost => (c.surfaceContainerHighest, heartColor(c)),
      _State.fresh => (c.surfaceContainerHighest, c.onSurface),
    };
    return _Look(
      fill: fill,
      mark: mark,
      iconName: modeIconName(m),
      dim: dim,
      lost: r.state == _State.lost,
      stateText: switch (r.state) {
        _State.fresh => tr.homeNotStarted,
        // (liar has no limit to name, and the tries of a blitz are each word's)
        _State.progress when !m.scored => tr.gameGuessCount(r.tries ?? 0),
        _State.progress => tr.homeTriesOf(r.tries ?? 0, dailyTriesOf(m)),
        _State.solved when m == GameMode.blitz && r.tries != null =>
          tr.blitzSolvedCount(r.tries!),
        _State.solved =>
          r.tries == null || r.tries == 0
              ? tr.gameSolved
              : tr.gameSolvedIn(r.tries!),
        _State.lost => tr.homeMissed,
      },
      flame: switch (r.state) {
        _State.solved => c.secondary,
        _State.progress => yellow,
        _ => dim,
      },
      verb: switch (r.state) {
        _State.fresh => tr.homePlay,
        _State.progress => tr.homeContinue,
        _ => tr.homeView,
      },
    );
  }

  static _Row _rowOf(String lang, String today, GameMode m) {
    final tier = appState.dailyLogOf(lang, m)[today];
    final e = appState.dailyFor(lang, today, m);
    final state = tier == null
        ? (e != null && !e.over ? _State.progress : _State.fresh)
        : tier >= dailySolved
        ? _State.solved
        : _State.lost;
    return _Row(
      m,
      state,
      state == _State.progress || state == _State.solved
          ? (state == _State.solved && m == GameMode.blitz
                ? _blitzSolved(lang, today)
                : e?.guesses.length)
          : null,
      appState.dailyStreakFor(lang, m),
      _hintedToday(lang, today, m),
      _aliveYesterday(appState.dailyLogOf(lang, m), today),
      state == _State.fresh ? appState.reigniteOffer(lang, m)?.streak : null,
    );
  }

  /// The words today's blitz run solved, from its history row.
  static int? _blitzSolved(String lang, String today) {
    try {
      return appState.history.blitzSolvedOn(today, lang);
    } catch (e) {
      appLog.w('today', 'could not count the words: ${e.runtimeType}');
      return null;
    }
  }

  /// Whether a streak ran up to yesterday, skipped days and all.
  static bool _aliveYesterday(Map<String, int> log, String today) {
    final yesterday = dailyShift(today, -1);
    return log[yesterday] != null && dailyStreakOf(log, yesterday) > 0;
  }

  /// Whether the daily of [m] on [today] was played with a hint.
  static bool _hintedToday(String lang, String today, GameMode m) {
    try {
      return dailyGamesOf(appState.history, lang, m)[today]?.hinted ?? false;
    } catch (e) {
      appLog.w('today', 'could not read the hints: ${e.runtimeType}');
      return false;
    }
  }

  /// `fri 13 nov`, from `2026-11-13` (see [dailyDateLabel]).
  static String _date(String ymd) {
    try {
      return dailyDateLabel(ymd);
    } catch (e) {
      appLog.w('today', 'the date could not be shown: ${e.runtimeType}');
      return ymd;
    }
  }

  /// One daily as a row of its [GroupedList]: the mode's icon on the fill of
  /// its state, the name, the state line with the streak, and the verb.
  GroupRow _groupRow(BuildContext context, _Row r) {
    final c = Theme.of(context).colorScheme;
    final look = _look(c, r);
    final m = r.mode;
    return GroupRow(
      key: ValueKey('today-row-${m.name}'),
      // a finished daily opens its game over screen, as it always did
      onTap: () => _play(context, m),
      leading: TonalTile(
        look.iconName,
        big: true,
        fill: look.fill,
        color: look.mark,
      ),
      title: Text(m.label, overflow: TextOverflow.ellipsis),
      subtitle: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          if (r.reignite == null)
            Text(
              look.stateText,
              style: TextStyle(
                fontSize: 13,
                color: look.lost ? heartColor(c) : look.dim,
                fontWeight: look.lost ? FontWeight.w700 : null,
              ),
            ),
          if (r.reignite != null)
            Text.rich(
              TextSpan(
                children: [
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: TablerIcon('flame', size: 14, color: c.primary),
                  ),
                  TextSpan(text: ' ${tr.homeReigniteAsk(r.reignite!)}'),
                ],
              ),
              key: ValueKey('today-reignite-${m.name}'),
              style: TextStyle(
                fontSize: 13,
                color: c.primary,
                fontWeight: FontWeight.w700,
              ),
            )
          else if (look.lost && r.streakEnded)
            Text(
              ' · ${tr.homeStreakEnded}',
              style: TextStyle(fontSize: 13, color: look.dim),
            )
          else if (!look.lost)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (r.hinted) ...[
                  TablerIcon('bulb', size: 14, color: yellowOf(c)),
                  const SizedBox(width: 6),
                ],
                TablerIcon('flame', size: 14, color: look.flame),
                Text(
                  ' ${r.streak}',
                  style: TextStyle(fontSize: 13, color: look.flame),
                ),
              ],
            ),
        ],
      ),
      trailing: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            look.verb,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: c.onSurface,
            ),
          ),
          DoneBy(m, gap: 5),
        ],
      ),
    );
  }

  /// Where a tap on the card of [s] goes, and the verb it carries.
  static String _verb(LadderStep s) => switch (s.name) {
    'skill, luck and risk' => tr.homeGotItArrow,
    'achievements' => tr.homeSeeThem,
    'your numbers' => tr.homeSeeIt,
    'every mode' => tr.homeGotItArrow,
    'my words' => tr.homeOpenIt,
    'learn' => tr.homeTryIt,
    _ => s.mode != null ? tr.homeHowItWorks : tr.homeTryIt,
  };

  Future<void> _go(BuildContext context, LadderStep s) async {
    try {
      final mode = s.mode;
      if (mode != null) {
        // a mode card is handled only once its lesson finished taught
        await _openLesson(context, mode);
        if (appState.isTaught(mode)) appState.markIntroCardDone(s.name);
        return;
      }
      appState.markIntroCardDone(s.name);
      if (s.name == 'every mode') {
        await showChooseDailies(context, play: (m) => _play(context, m));
        return;
      }
      final route = switch (s.name) {
        'achievements' => Routes.achievements,
        'your numbers' => Routes.history,
        'my words' => Routes.words,
        'learn' => Routes.learn,
        _ => null,
      };
      if (route != null) await Navigator.pushNamed(context, route);
    } catch (e) {
      appLog.w('today', 'could not open the card: ${e.runtimeType}');
    }
  }

  /// The card of what just opened: a tap takes the player into it.
  Widget _newCard(
    BuildContext context,
    ColorScheme c,
    Color dim,
    LadderStep s,
  ) {
    return InkWell(
      key: ValueKey('today-new-${s.name}'),
      borderRadius: BorderRadius.circular(radiusContainer),
      onTap: () => _go(context, s),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: c.secondaryContainer,
            borderRadius: BorderRadius.circular(radiusContainer),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  tr.homeNew,
                  style: const TextStyle(fontSize: captionSize),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                s.title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                s.text,
                style: TextStyle(fontSize: captionSize, color: dim),
              ),
              const SizedBox(height: 8),
              Text(
                _verb(s),
                style: TextStyle(fontSize: captionSize, color: c.primary),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openLesson(BuildContext context, GameMode mode) async {
    try {
      await Navigator.of(context).push(
        AppPageRoute<void>(
          builder: (ctx) => ModeLessonPage(
            mode: mode,
            onDone: () {
              try {
                Navigator.of(ctx).pop();
              } catch (e) {
                appLog.w(
                  'today',
                  'could not leave the lesson: ${e.runtimeType}',
                );
              }
            },
          ),
        ),
      );
    } catch (e) {
      appLog.w('today', 'could not open the lesson: ${e.runtimeType}');
    }
  }

  /// The slow-introduction card: the earliest reached step not yet handled, at
  /// most one, so that the page is never crowded. A mode that is taught, or not
  /// in the language's loop, is skipped. The card waits however many games pass.
  List<Widget> _cards(BuildContext context, String lang) {
    final c = Theme.of(context).colorScheme;
    final dim = c.onSurface.withValues(alpha: dimAlpha);
    final loop = GameMode.loopFor(lang);
    for (final s in reached(appState.level)) {
      if (appState.introCardsDone.contains(s.name)) continue;
      final m = s.mode;
      if (m != null && (appState.isTaught(m) || !loop.contains(m))) continue;
      return [const SizedBox(height: 16), _newCard(context, c, dim, s)];
    }
    return const [];
  }

  /// After "i know how lexodle works" (issue #253): what opens as the player
  /// plays, from the ladder, and a switch that opens everything now. Gone once
  /// play has opened every line.
  List<Widget> _skipCard(BuildContext context, String lang) {
    if (!appState.skippedFirstRun && !appState.firstRunToured) {
      return const [];
    }
    final lines = skipLadderLines(lang, appState.earnedLevel);
    if (lines.isEmpty) return const [];
    final c = Theme.of(context).colorScheme;
    final fg = c.onSecondaryContainer;
    final soft = fg.withValues(alpha: .75);
    void toggle(bool on) {
      try {
        appState.setShowEverything(on);
      } catch (e) {
        appLog.w('today', 'could not open everything: ${e.runtimeType}');
      }
    }

    return [
      const SizedBox(height: 16),
      Container(
        key: const ValueKey('today-skip-card'),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: c.secondaryContainer,
          borderRadius: BorderRadius.circular(radiusContainer),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr.homeMoreOpens,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              tr.homeStartsSmall,
              style: TextStyle(fontSize: captionSize, height: 1.5, color: soft),
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < lines.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 62,
                      child: Text(
                        i == 0
                            ? tr.settingsGames(lines[i].$1)
                            : '${lines[i].$1}',
                        style: TextStyle(fontSize: captionSize, color: soft),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        lines[i].$2,
                        style: TextStyle(
                          fontSize: captionSize,
                          fontWeight: FontWeight.w500,
                          color: fg,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            Divider(
              height: 0.75,
              thickness: 0.75,
              color: fg.withValues(alpha: .25),
            ),
            InkWell(
              onTap: () => toggle(!appState.showEverything),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 54),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        tr.homeShowEverything,
                        style: TextStyle(fontSize: 14, color: fg),
                      ),
                    ),
                    Semantics(
                      label: tr.homeShowEverything,
                      child: Switch(
                        key: const ValueKey('today-show-everything'),
                        value: appState.showEverything,
                        onChanged: toggle,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ];
  }

  /// The free play slider of the bar: the open modes side by side, the one
  /// under the rectangle is the free play mode.
  Widget _modeButton(BuildContext context) {
    final loop = GameMode.loopFor(appState.lang);
    var open = [
      for (final m in openModes(appState.level))
        if (loop.contains(m)) m,
    ];
    if (open.isEmpty) open = [GameMode.classic];
    if (afterDarkIn(appState.lang)) open.add(GameMode.afterDark);
    final shown = open.contains(appState.mode) ? appState.mode : open.first;
    // (its words are few: a length can have too few to play)
    final why = shown == GameMode.afterDark
        ? afterDarkTooFew(appState.length)
        : null;
    return KeyedSubtree(
      key: const ValueKey('today-free-play'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (why != null) _tooFew(context, why),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ChoiceSlider<GameMode>(
                  id: 'free-play',
                  title: tr.homeFreePlay,
                  caption: tr.homeFreePlay,
                  float: true,
                  compact: true,
                  items: [
                    for (final m in open)
                      ChoiceItem<GameMode>(
                        value: m,
                        label: m.label,
                        icon: modeIconName(m),
                      ),
                  ],
                  selected: shown,
                  onChanged: (m) {
                    try {
                      appState.setup(mode: m);
                    } catch (e) {
                      appLog.w(
                        'today',
                        'could not change the mode: ${e.runtimeType}',
                      );
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              // the name opens the list of modes, so the game starts from here
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(radiusElement),
                  boxShadow: floatShadow(context),
                ),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: FilledButton(
                    key: const ValueKey('free-play-start'),
                    style: FilledButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: why != null
                        ? null
                        : () {
                            try {
                              if (shown != appState.mode)
                                appState.setup(mode: shown);
                            } catch (e) {
                              appLog.w(
                                'today',
                                'could not set the mode: ${e.runtimeType}',
                              );
                            }
                            _freePlay(context);
                          },
                    child: const Icon(Icons.play_arrow),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Why the button under it is off; a tap opens where the length is chosen.
  Widget _tooFew(BuildContext context, String why) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radiusElement),
        boxShadow: floatShadow(context),
      ),
      child: Material(
        color: tonesOf(context).s2,
        borderRadius: BorderRadius.circular(radiusElement),
        child: InkWell(
          key: const ValueKey('free-play-too-few'),
          borderRadius: BorderRadius.circular(radiusElement),
          onTap: () => Navigator.pushNamed(context, Routes.gameModes),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Text(
              '${tr.homeLetters(appState.length)} · $why',
              style: const TextStyle(fontSize: captionSize, height: 1.4),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _bottomBar(BuildContext context, ColorScheme c) {
    return Container(
      key: const ValueKey('today-bar'),
      // no background: the strip floats on its shadows over the list
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [_modeButton(context)],
      ),
    );
  }
}

/// Says, to someone who signed in at the first launch and has games elsewhere,
/// what came with them and what did not. It stays until it is closed.
class _WelcomeBack extends StatelessWidget {
  const _WelcomeBack();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([FirstRunSignals.welcomeBack, appState]),
    builder: (context, _) => FirstRunSignals.welcomeBack.value
        ? _card(context)
        : const SizedBox.shrink(),
  );

  Widget _card(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final p = appState.profile;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TonalCard(
        key: const ValueKey('today-welcome-back'),
        padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 4, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.hasName
                        ? tr.firstrunWelcomeBackName(p.name.trim())
                        : tr.firstrunWelcomeBack,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    tr.firstrunCameAcross,
                    style: TextStyle(
                      fontSize: captionSize,
                      height: 1.4,
                      color: c.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              key: const ValueKey('today-welcome-close'),
              tooltip: tr.homeDismiss,
              onPressed: () => FirstRunSignals.welcomeBack.value = false,
              icon: const Icon(Icons.close, size: 20),
            ),
          ],
        ),
      ),
    );
  }
}
