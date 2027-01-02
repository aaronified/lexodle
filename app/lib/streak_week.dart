import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'analysis.dart' show summarise;
import 'app_log.dart';
import 'daily.dart';
import 'flick.dart';
import 'main.dart';
import 'mode_wheel.dart' show modeIconName;
import 'modes.dart';
import 'open_review.dart';
import 'routes.dart' show Routes;
import 'tonal.dart';
import 'ui.dart';
import 'ui_kit.dart';
import 'words.dart';
import 'l10n/tr.dart';

/// How a day of a daily log looks in the streak week and its month.
enum _Mark { solved, double, ongoing, lost, skipped, none }

List<String> get _months => [
  tr.homeMonth1,
  tr.homeMonth2,
  tr.homeMonth3,
  tr.homeMonth4,
  tr.homeMonth5,
  tr.homeMonth6,
  tr.homeMonth7,
  tr.homeMonth8,
  tr.homeMonth9,
  tr.homeMonth10,
  tr.homeMonth11,
  tr.homeMonth12,
];

/// The streak of one daily at a time: pills for the modes that have a daily and
/// are chosen, the streak and best, the last seven days (today last) with a
/// mark each, and a button that opens the current month with a stamp a day and
/// a legend under it. In the week, green flames are solved days (two for a super solved), yellow is today still
/// to play or under way, a skull a daily played and lost, a dim flame a day not
/// played. It listens to [appState] for itself.
class StreakWeek extends StatefulWidget {
  const StreakWeek({super.key});

  @override
  State<StreakWeek> createState() => _StreakWeekState();
}

class _StreakWeekState extends State<StreakWeek>
    with SingleTickerProviderStateMixin {
  GameMode? _picked;
  bool _month = false;

  /// The month the calendar shows, as the first of it; null: the current one.
  /// It opens on the current month each time.
  DateTime? _viewing;
  bool _opening = false;

  static const _time = Duration(milliseconds: 200);
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: _time,
  )..addListener(_tick);

  /// How far the card has been dragged, in pages: positive shows the next mode,
  /// negative the previous. The calendar follows the finger.
  double _shift = 0;

  /// The glide's path in pages from the mode at [_start] of [_modes].
  double _from = 0, _to = 0;
  int _start = 0;
  List<GameMode> _modes = const [];

  /// Running over several modes on a flick; and caught there by a finger.
  bool _gliding = false, _caught = false;

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  GameMode _current(List<GameMode> modes) => modes.contains(_picked)
      ? _picked!
      : modes.contains(appState.mode)
      ? appState.mode
      : modes.isNotEmpty
      ? modes.first
      : appState.mode;

  /// Puts the card [at] pages from [_start]: the nearest mode, and how far off
  /// it is.
  void _put(double at) {
    final k = at.round();
    if (_modes.isNotEmpty) {
      _picked = _modes[(_start + k).clamp(0, _modes.length - 1)];
    }
    _shift = at - k;
  }

  void _tick() {
    final t = Curves.easeOutCubic.transform(_anim.value);
    final at = _from + (_to - _from) * t;
    setState(() => _gliding ? _put(at) : _shift = at);
  }

  /// Runs on to the mode [step] pages on (+1 next, -1 previous, 0 stay) from
  /// where the finger left it, then makes that mode the one in view.
  void _settle(List<GameMode> modes, int step, {double velocity = 0}) {
    try {
      _caught = false;
      _anim.stop();
      _modes = modes;
      _start = math.max(0, modes.indexOf(_current(modes)));
      _from = _shift;
      _to = step.toDouble();
      _gliding = step.abs() > 1;
      void land() {
        if (!mounted) return;
        setState(() {
          if (step != 0 && modes.length > 1) {
            _picked = modes[(_start + step).clamp(0, modes.length - 1)];
          }
          _shift = 0;
          _gliding = false;
        });
      }

      if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
        land();
        return;
      }
      _anim.duration = _gliding
          ? glideTime(
              (_to - _from) * (context.size?.width ?? 0),
              velocity,
              _time,
            )
          : _time;
      _anim.forward(from: 0).then((_) => land());
    } catch (e) {
      appLog.w('streak_week', 'could not change the mode: ${e.runtimeType}');
      if (mounted) setState(() => _shift = 0);
    }
  }

  /// A finger put down stops a glide where it is.
  void _catch(PointerDownEvent _) {
    if (!_gliding) return;
    _anim.stop();
    _gliding = false;
    _caught = true;
  }

  /// A finger that caught a glide and left without dragging settles it.
  void _lift(PointerEvent _) {
    if (!_caught) return;
    scheduleMicrotask(() {
      if (mounted && _caught) _settle(_modes, 0);
    });
  }

  /// Opens the review of the daily of [mode] on [date], the screen the history
  /// opens for that game.
  Future<void> _openDay(String lang, GameMode mode, String date) async {
    if (_opening) return;
    _opening = true;
    try {
      final g = dailyGamesOf(appState.history, lang, mode)[date];
      if (g == null) return;
      final langs = WordBank.loadedLanguages ?? await WordBank.languages();
      final language = langs.where((l) => l.code == g.lang).firstOrNull;
      if (language == null || !mounted) return;
      final why = await openGameReview(context, appState.history, g, language);
      if (why != null && mounted) showToast(context, why);
    } catch (e) {
      appLog.w('streak_week', 'could not open a day: ${e.runtimeType}');
      if (mounted) showToast(context, tr.homeCouldNotOpenDay);
    } finally {
      _opening = false;
    }
  }

  /// A tap on a day of the streak: a day played opens its game as it ended; a day missed or left unfinished
  /// opens as practice (nothing counts), and today as the daily itself.
  Future<void> _tapDay(
    String lang,
    GameMode mode,
    String date,
    _Mark m,
    String today,
  ) async {
    // no day of a daily that had not started
    if (_opening || !mode.hasDailyOn(date)) return;
    try {
      final played = m == _Mark.solved || m == _Mark.double || m == _Mark.lost;
      final navigator = Navigator.of(context);
      final kept = played ? keptDailyDay(lang, mode, date) : null;
      if (kept != null) {
        // the day as it ended: its own save, or played back from the history
        await navigator.pushNamed(Routes.daily, arguments: kept);
      } else if (played &&
          dailyGamesOf(appState.history, lang, mode)[date] != null) {
        await _openDay(lang, mode, date);
      } else if (date == today) {
        await navigator.pushNamed(Routes.daily, arguments: mode);
      } else {
        await navigator.pushNamed(
          Routes.daily,
          arguments: DailyDay(mode, date, practice: true),
        );
      }
    } catch (e) {
      appLog.w('streak_week', 'could not open a day: ${e.runtimeType}');
      if (mounted) showToast(context, tr.homeCouldNotOpenDay);
    }
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: appState, builder: _build);

  Widget _build(BuildContext context, Widget? _) {
    final c = Theme.of(context).colorScheme;
    final lang = appState.lang;
    final modes = appState.dailiesOf(lang);
    final mode = _current(modes);
    final index = modes.indexOf(mode);
    final last = modes.length - 1;
    // the dot of the page nearest the middle while it is being dragged
    final at = index < 0 ? 0 : (index + _shift).round().clamp(0, last);

    final dots = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < modes.length; i++)
          Container(
            key: ValueKey('sw-dot-$i'),
            width: 6,
            height: 6,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i == at ? c.onSurface : c.onSurface.withValues(alpha: .25),
            ),
          ),
      ],
    );

    return TonalCard(
      key: const ValueKey('streak-week'),
      child: LayoutBuilder(
        builder: (context, box) {
          final width = box.maxWidth;
          final many = modes.length > 1;
          // no looping: nothing before the first mode or after the last
          final lo = index > 0 ? -1.0 : 0.0;
          final hi = index >= 0 && index < last ? 1.0 : 0.0;
          final card = Semantics(
            container: true,
            label: tr.homeStreak,
            value: mode.label,
            increasedValue: index < last ? modes[index + 1].label : null,
            decreasedValue: index > 0 ? modes[index - 1].label : null,
            onIncrease: many && index < last ? () => _settle(modes, 1) : null,
            onDecrease: many && index > 0 ? () => _settle(modes, -1) : null,
            child: GestureDetector(
              key: const ValueKey('sw-swipe'),
              behavior: HitTestBehavior.translucent,
              onHorizontalDragStart: many ? (_) => _anim.stop() : null,
              onHorizontalDragUpdate: many
                  ? (d) => setState(
                      () =>
                          _shift = (_shift - d.delta.dx / width).clamp(lo, hi),
                    )
                  : null,
              onHorizontalDragEnd: many
                  ? (d) {
                      _caught = false;
                      final v = d.primaryVelocity ?? 0;
                      final go = _shift.abs() > .25 || v.abs() > 700;
                      final dir = _shift != 0
                          ? (_shift > 0 ? 1 : -1)
                          : (v < 0 ? 1 : -1);
                      final ok = dir > 0 ? index < last : index > 0;
                      if (v.abs() > 700) {
                        // a hard flick carries on, as far as the end
                        final flung = v < 0 ? 1 : -1;
                        final room = flung > 0 ? last - index : index;
                        final steps = math.min(room, flickSteps(v, last));
                        if (steps > 1) {
                          return _settle(modes, flung * steps, velocity: v);
                        }
                      }
                      _settle(modes, go && ok ? dir : 0);
                    }
                  : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _slid(c, lang, modes, mode, width, top: true),
                  if (many) ...[const SizedBox(height: 4), dots],
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      key: const ValueKey('sw-month-toggle'),
                      onPressed: () => setState(() {
                        _month = !_month;
                        _viewing = null;
                      }),
                      child: Text(
                        _month ? tr.homeBackToWeek : tr.homeShowMonth,
                      ),
                    ),
                  ),
                  _slid(c, lang, modes, mode, width, top: false),
                ],
              ),
            ),
          );
          return Listener(
            onPointerDown: _catch,
            onPointerUp: _lift,
            onPointerCancel: _lift,
            child: card,
          );
        },
      ),
    );
  }

  /// One part of the card, moved sideways with the finger: the page
  /// of [mode] and, while the ratchet is between two modes, its neighbour.
  Widget _slid(
    ColorScheme c,
    String lang,
    List<GameMode> modes,
    GameMode mode,
    double width, {
    required bool top,
  }) {
    Widget part(GameMode m) {
      final (t, b) = _page(c, lang, m);
      return top ? t : b;
    }

    final index = modes.indexOf(mode);
    final shift = index < 0 ? 0.0 : _shift.clamp(-1.0, 1.0);
    final other = index + (shift > 0 ? 1 : -1);
    if (shift == 0 || other < 0 || other >= modes.length) return part(mode);
    return ClipRect(
      child: Stack(
        children: [
          Transform.translate(
            offset: Offset(-shift * width, 0),
            child: part(mode),
          ),
          Positioned(
            top: 0,
            left: 0,
            width: width,
            child: Transform.translate(
              offset: Offset((shift > 0 ? 1 - shift : -1 - shift) * width, 0),
              child: part(modes[other]),
            ),
          ),
        ],
      ),
    );
  }

  /// One of the two arrows beside the month name: a tonal square, dim when
  /// there is no month that way.
  Widget _monthArrow(
    ColorScheme c,
    Key key,
    IconData icon,
    String label,
    VoidCallback? onTap,
  ) {
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(radiusElement),
        child: Container(
          width: 36,
          height: 40,
          decoration: BoxDecoration(
            color: tonesOf(context).s2,
            borderRadius: BorderRadius.circular(radiusElement),
          ),
          child: Icon(
            icon,
            size: 20,
            color: onTap == null
                ? c.onSurface.withValues(alpha: .3)
                : c.onSurface,
          ),
        ),
      ),
    );
  }

  /// One number of the card's strip with its small label under it.
  Widget _stat(
    ColorScheme c,
    String value,
    String label,
    Key key, {
    Color? color,
  }) => Expanded(
    flex: 2,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          key: key,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        // a long word in another language shrinks, not breaks in two
        OneLine(
          label,
          alignment: Alignment.center,
          style: TextStyle(
            fontSize: captionSize,
            color: c.onSurface.withValues(alpha: dimAlpha),
          ),
        ),
      ],
    ),
  );

  /// The content of the card for one mode, in the two parts that move with the
  /// finger: the mode's name, the streak line and the week (top), and the month with its legend
  /// (bottom). The month button between them stays where it is.
  (Widget, Widget) _page(ColorScheme c, String lang, GameMode mode) {
    final today = dailyDate();
    final log = appState.dailyLogOf(lang, mode);
    final streak = appState.dailyStreakFor(lang, mode);
    final best = appState.dailyBestOf(lang, mode);
    // what is won and how well it is played, in this language and mode
    final h = appState.history;
    final played = summarise(h, [
      for (final g in h.scoredGames)
        if (g.lang == lang && g.mode == mode) g,
    ]);

    var underWay = false;
    try {
      final e = appState.dailyFor(lang, today, mode);
      underWay = e != null && !e.over && e.guesses.isNotEmpty;
    } catch (e) {
      appLog.w('streak_week', 'could not read the daily: ${e.runtimeType}');
    }

    _Mark markOf(String date) {
      final t = log[date];
      if (t == dailyMissed) return _Mark.lost;
      if (t == dailyDouble) return _Mark.double;
      if (t == dailySolved) return _Mark.solved;
      if (t == dailySkipped) return _Mark.skipped;
      if (date == today && (underWay || streak > 0)) return _Mark.ongoing;
      return _Mark.none;
    }

    Color colorOf(_Mark m) => switch (m) {
      _Mark.solved || _Mark.double => c.secondary,
      _Mark.ongoing => yellowOf(c),
      _Mark.lost => heartColor(c),
      _Mark.skipped => c.primary,
      _Mark.none => c.outlineVariant,
    };

    String describe(_Mark m) => switch (m) {
      _Mark.solved => tr.gameSolved,
      _Mark.double => tr.homeSuperSolved,
      _Mark.ongoing => tr.homeOngoing,
      _Mark.lost => tr.homeNotSolved,
      _Mark.skipped => tr.homeSkipped,
      _Mark.none => tr.homeNotPlayed,
    };

    // the days of the week a hint was used on, from the games kept
    final hintedDays = <String>{};
    try {
      for (final e in dailyGamesOf(appState.history, lang, mode).entries) {
        if (e.value.hinted && e.value.countsAsDaily) hintedDays.add(e.key);
      }
    } catch (e) {
      appLog.w('streak_week', 'could not read the hints: ${e.runtimeType}');
    }

    /// [flame] with a small bulb on its corner when a hint was used that day.
    Widget withBulb(String date, Widget flame, double size) {
      if (!hintedDays.contains(date)) return flame;
      final d = size * .6;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          flame,
          Positioned(
            right: -d * .45,
            bottom: -d * .2,
            child: Container(
              key: ValueKey('sw-bulb-$date'),
              width: d,
              height: d,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: tonesOf(context).s2,
              ),
              child: Center(
                child: TablerIcon('bulb', size: d * .7, color: yellowOf(c)),
              ),
            ),
          ),
        ],
      );
    }

    Widget flames(String id, _Mark m, double size) {
      final color = colorOf(m);
      if (m == _Mark.lost) {
        return TablerIcon(
          'skull',
          key: ValueKey('sw-skull-$id'),
          size: size,
          color: color,
        );
      }
      if (m == _Mark.skipped) {
        return TablerIcon(
          'player-track-next',
          key: ValueKey('sw-skip-$id'),
          size: size,
          color: color,
        );
      }
      if (m != _Mark.double) {
        return TablerIcon(
          'flame',
          key: ValueKey('sw-flame-$id-0'),
          size: size,
          color: color,
        );
      }
      final s = size * .82;
      return SizedBox(
        width: size + s * .4,
        height: size,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              child: TablerIcon(
                'flame',
                key: ValueKey('sw-flame-$id-0'),
                size: s,
                color: color,
              ),
            ),
            Positioned(
              right: 0,
              child: TablerIcon(
                'flame',
                key: ValueKey('sw-flame-$id-1'),
                size: s,
                color: color,
              ),
            ),
          ],
        ),
      );
    }

    Widget cell(
      String prefix,
      String date, {
      required Widget content,
      required bool mark,
      VoidCallback? onTap,
    }) {
      final m = markOf(date);
      final isToday = date == today;
      final box = Container(
        key: ValueKey('sw-$prefix-$date'),
        margin: const EdgeInsets.all(1),
        padding: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(
          color: isToday ? c.secondaryContainer : null,
          borderRadius: BorderRadius.circular(radiusInner),
        ),
        child: Center(heightFactor: 1, child: content),
      );
      return Semantics(
        container: true,
        excludeSemantics: true,
        button: onTap != null,
        onTap: onTap,
        label: mark ? tr.homeDaySpoken(date, describe(m)) : date,
        child: onTap == null
            ? box
            : InkWell(
                key: ValueKey('sw-open-$date'),
                borderRadius: BorderRadius.circular(radiusInner),
                onTap: onTap,
                child: box,
              ),
      );
    }

    Widget dim(String t) => Text(
      t,
      style: TextStyle(
        fontSize: captionSize,
        color: c.onSurface.withValues(alpha: dimAlpha),
      ),
    );

    final week = dailyRolling(today);
    final weekRow = Row(
      children: [
        for (final date in week)
          Expanded(
            child: cell(
              'week',
              date,
              mark: true,
              onTap: () => _tapDay(lang, mode, date, markOf(date), today),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  dim(dailyLetter(date)),
                  const SizedBox(height: 4),
                  withBulb(date, flames('w-$date', markOf(date), 22), 22),
                ],
              ),
            ),
          ),
      ],
    );

    // the month on show: the current one to begin with, never a future one,
    // never before the first month the log has a day in
    final nowDate = DateTime.tryParse(today);
    final curFirst = nowDate == null
        ? null
        : DateTime.utc(nowDate.year, nowDate.month, 1);
    DateTime? firstLogged;
    for (final k in log.keys) {
      final t = DateTime.tryParse(k);
      if (t == null) continue;
      final f = DateTime.utc(t.year, t.month, 1);
      if (firstLogged == null || f.isBefore(firstLogged)) firstLogged = f;
    }
    var view = _viewing ?? curFirst;
    if (view != null && curFirst != null) {
      if (view.isAfter(curFirst)) view = curFirst;
      final lo = firstLogged ?? curFirst;
      if (view.isBefore(lo.isAfter(curFirst) ? curFirst : lo)) {
        view = lo.isAfter(curFirst) ? curFirst : lo;
      }
    }
    final canBack =
        view != null && firstLogged != null && view.isAfter(firstLogged);
    final canForward =
        view != null && curFirst != null && view.isBefore(curFirst);
    void goMonth(int by) {
      if (view == null) return;
      setState(() => _viewing = DateTime.utc(view!.year, view.month + by, 1));
    }

    Widget monthGrid(double stampSize) {
      final d = view;
      if (d == null) return const SizedBox.shrink();
      final first = DateTime.utc(d.year, d.month, 1);
      final days = DateTime.utc(d.year, d.month + 1, 0).day;
      final lead = first.weekday - 1; // monday first
      final rows = ((lead + days) / 7).ceil();
      Widget empty() => SizedBox(height: stampSize + 10);
      return Column(
        children: [
          Row(
            children: [
              for (final h in [
                tr.helpDayShort1,
                tr.helpDayShort2,
                tr.helpDayShort3,
                tr.helpDayShort4,
                tr.helpDayShort5,
                tr.helpDayShort6,
                tr.helpDayShort7,
              ])
                Expanded(child: Center(child: dim(h))),
            ],
          ),
          const SizedBox(height: 4),
          for (var r = 0; r < rows; r++)
            Row(
              children: [
                for (var k = 0; k < 7; k++)
                  Expanded(
                    child: () {
                      final day = r * 7 + k - lead + 1;
                      if (day < 1 || day > days) return empty();
                      final date = dailyShift(
                        '${d.year.toString().padLeft(4, '0')}-'
                        '${d.month.toString().padLeft(2, '0')}-01',
                        day - 1,
                      );
                      // days still to come have no mark, only their number
                      final past = date.compareTo(today) <= 0;
                      final m = markOf(date);
                      return cell(
                        'month',
                        date,
                        mark: past,
                        onTap: past
                            ? () => _tapDay(lang, mode, date, m, today)
                            : null,
                        content: withBulb(
                          date,
                          _DayStamp(
                            key: past ? ValueKey('sw-stamp-$date') : null,
                            mark: past ? m : null,
                            size: stampSize,
                            day: '$day',
                          ),
                          stampSize * .6,
                        ),
                      );
                    }(),
                  ),
              ],
            ),
        ],
      );
    }

    Widget legendItem(String label, Widget icon) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        icon,
        const SizedBox(width: 6),
        Flexible(
          child: Text(label, style: const TextStyle(fontSize: captionSize)),
        ),
      ],
    );
    // every stamp is the same size, in the calendar and here
    Widget legend(double size) {
      Widget stamp(_Mark m) =>
          _DayStamp(key: ValueKey('sw-legend-${m.name}'), mark: m, size: size);
      return Column(
        key: const ValueKey('sw-legend'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          dim(tr.homeStampNote),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 8,
            children: [
              legendItem(tr.gameSolved, stamp(_Mark.solved)),
              legendItem(tr.homeSuperSolved, stamp(_Mark.double)),
              legendItem(tr.homeOngoing, stamp(_Mark.ongoing)),
              legendItem(tr.homeNotSolved, stamp(_Mark.lost)),
              legendItem(tr.homeNotPlayed, stamp(_Mark.none)),
              legendItem(tr.homeSkipped, stamp(_Mark.skipped)),
              legendItem(
                tr.homeToday,
                Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    color: c.secondaryContainer,
                    borderRadius: BorderRadius.circular(radiusInner),
                  ),
                ),
              ),
              legendItem(
                tr.homeStampHint,
                SizedBox(
                  width: size,
                  height: size,
                  child: Center(
                    child: TablerIcon(
                      'bulb',
                      size: size * .6,
                      color: yellowOf(c),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      );
    }

    final streakColor = streak > 0
        ? (markOf(today) == _Mark.ongoing ? yellowOf(c) : c.secondary)
        : c.outlineVariant;

    final top = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TablerIcon(modeIconName(mode), size: 22, color: c.primary),
            const SizedBox(width: 8),
            Text(
              mode.label,
              key: const ValueKey('sw-header-mode'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Semantics(
          container: true,
          excludeSemantics: true,
          label: tr.homeStreakSpoken(streak, mode.label, best),
          child: Row(
            children: [
              TablerIcon(
                'flame',
                key: const ValueKey('sw-streak-flame'),
                size: 34,
                color: streakColor,
              ),
              const SizedBox(width: 6),
              Text(
                '$streak',
                key: const ValueKey('sw-streak-count'),
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 3,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Caption(tr.homeDayStreak),
                ),
              ),
              _stat(c, '$best', tr.homeBest, const ValueKey('sw-streak-best')),
              _stat(
                c,
                played.isEmpty ? '–' : '${played.winRate.round()}%',
                tr.homeWon,
                const ValueKey('sw-won'),
              ),
              _stat(
                c,
                played.scored == 0 ? '–' : '${played.skill.round()}',
                tr.gameSkill,
                const ValueKey('sw-skill'),
                color: skillColor(c),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (!_month) ...[weekRow, const SizedBox(height: 12)],
      ],
    );
    final bottom = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_month) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  view == null
                      ? ''
                      : '${_months[view.month - 1]}'
                            '${curFirst != null && view.year != curFirst.year ? ' ${view.year}' : ''}',
                  key: const ValueKey('sw-month-title'),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              _monthArrow(
                c,
                const ValueKey('sw-month-prev'),
                Icons.chevron_left,
                tr.homeEarlierMonth,
                canBack ? () => goMonth(-1) : null,
              ),
              const SizedBox(width: 4),
              _monthArrow(
                c,
                const ValueKey('sw-month-next'),
                Icons.chevron_right,
                tr.homeLaterMonth,
                canForward ? () => goMonth(1) : null,
              ),
            ],
          ),
          const SizedBox(height: 6),
          LayoutBuilder(
            builder: (context, box) {
              // as large as a seventh of the row allows
              final size = math.min(36.0, box.maxWidth / 7 - 4);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  monthGrid(size),
                  const SizedBox(height: 12),
                  legend(size),
                ],
              );
            },
          ),
        ],
      ],
    );
    return (top, bottom);
  }
}

/// The stamp of one day of the month, a circle of one [size] for every mark:
/// a green ring solved, a double ring super solved, a dashed yellow ring still
/// going, a red ring not solved, a dotted pink ring skipped (reignited), a grey
/// ring not played. A day to come ([mark]
/// null) is its number alone.
class _DayStamp extends StatelessWidget {
  const _DayStamp({
    super.key,
    required this.mark,
    required this.size,
    this.day,
  });
  final _Mark? mark;
  final double size;
  final String? day;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final m = mark;
    final dim = c.onSurface.withValues(alpha: .45);
    final color = switch (m) {
      _Mark.solved || _Mark.double => c.secondary,
      _Mark.ongoing => yellowOf(c),
      _Mark.lost => heartColor(c),
      _Mark.skipped => c.primary,
      _Mark.none => c.outlineVariant,
      null => Colors.transparent,
    };
    final plain = m == null || m == _Mark.none;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _StampRing(m, color),
        child: day == null
            // the legend's skipped stamp carries the week row's skip mark
            ? (m == _Mark.skipped
                  ? Center(
                      child: TablerIcon(
                        'player-track-next',
                        size: size * .5,
                        color: color,
                      ),
                    )
                  : null)
            : Padding(
                padding: const EdgeInsets.all(7),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      day!,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: plain ? null : FontWeight.bold,
                        color: plain ? dim : color,
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class _StampRing extends CustomPainter {
  const _StampRing(this.mark, this.color);
  final _Mark? mark;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (mark == null) return;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = color;
    final centre = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 1;
    if (mark == _Mark.ongoing) {
      const dashes = 10;
      for (var i = 0; i < dashes; i++) {
        canvas.drawArc(
          Rect.fromCircle(center: centre, radius: r),
          i * 2 * math.pi / dashes,
          math.pi / dashes * 1.2,
          false,
          p,
        );
      }
      return;
    }
    if (mark == _Mark.skipped) {
      const dots = 18;
      for (var i = 0; i < dots; i++) {
        canvas.drawArc(
          Rect.fromCircle(center: centre, radius: r),
          i * 2 * math.pi / dots,
          math.pi / dots * .35,
          false,
          p,
        );
      }
      return;
    }
    canvas.drawCircle(centre, r, p);
    if (mark == _Mark.double) canvas.drawCircle(centre, r - 4, p);
  }

  @override
  bool shouldRepaint(_StampRing old) => old.mark != mark || old.color != color;
}
