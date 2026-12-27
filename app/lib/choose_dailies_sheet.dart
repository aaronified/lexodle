import 'package:flutter/material.dart';

import 'app_log.dart';
import 'daily.dart' show dailyTriesOf;
import 'ladder.dart';
import 'main.dart';
import 'mode_wheel.dart' show modeIconName;
import 'modes.dart';
import 'today_prefs.dart';
import 'tonal.dart';
import 'ui.dart';
import 'ui_kit.dart';
import 'l10n/tr.dart';

/// Opens the sheet where the player chooses their dailies: one row per game
/// mode with a daily, a switch that shows or hides it on Today, a handle to put
/// the rows in their own order (shown under "my order"), and a segmented control
/// that says how Today is sorted. The switches apply at once; there is no "done"
/// button. [play] starts a daily the player has hidden (the sheet closes first);
/// without it no "play" is offered.
Future<void> showChooseDailies(
  BuildContext context, {
  Future<void> Function(GameMode)? play,
}) => showAppSheet<void>(
  context,
  builder: (_) => _ChooseDailiesSheet(play: play),
);

class _ChooseDailiesSheet extends StatelessWidget {
  const _ChooseDailiesSheet({this.play});

  final Future<void> Function(GameMode)? play;

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: appState, builder: _build);

  Widget _build(BuildContext context, Widget? _) {
    final c = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final lang = appState.lang;
    final chosen = appState.dailiesOf(lang);
    final level = appState.level;
    // until the step opens, no locked mode is named
    final everyMode = appState.stepOpen('every mode');
    final dim = c.onSurface.withValues(alpha: dimAlpha);
    final shown = orderModes([
      for (final m in GameMode.loopFor(lang))
        if (m.hasDaily && (everyMode || isOpen(m, level))) m,
    ], appState.dailyOrder);
    Widget caption(String t) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: pageMargin, vertical: 4),
      child: Caption(t),
    );
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(title: Text(tr.homeChooseDailies)),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      pageMargin,
                      0,
                      pageMargin,
                      12,
                    ),
                    child: Text(
                      tr.homeHiddenKeeps,
                      style: text.bodySmall?.copyWith(
                        fontSize: 13,
                        height: 1.6,
                        color: dim,
                      ),
                    ),
                  ),
                  caption(tr.homeSortTodayBy),
                  _sortControl(),
                  caption(tr.homeDailies),
                  ReorderableListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    buildDefaultDragHandles: false,
                    itemCount: shown.length,
                    onReorderItem: (from, to) => _reorder(shown, from, to),
                    itemBuilder: (context, i) => _row(
                      context,
                      shown[i],
                      index: i,
                      count: shown.length,
                      chosen: chosen,
                      level: level,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The sort control: the four sorts side by side, the pick in the green.
  Widget _sortControl() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(pageMargin, 4, pageMargin, 12),
      child: SegmentTrack(
        key: const ValueKey('sort'),
        wrap: true,
        items: [
          for (final s in TodaySort.values)
            (
              s.label,
              appState.todaySort == s,
              () => _sort(s),
              ValueKey('sort-${s.name}'),
            ),
        ],
      ),
    );
  }

  void _sort(TodaySort s) {
    try {
      appState.setTodaySort(s);
    } catch (e) {
      appLog.w('choose-dailies', 'could not set the sort: ${e.runtimeType}');
    }
  }

  void _reorder(List<GameMode> shown, int from, int to) {
    try {
      final list = [...shown];
      list.insert(to, list.removeAt(from));
      appState.setDailyOrder([
        ...list,
        for (final m in appState.dailyOrder)
          if (!list.contains(m)) m,
      ]);
    } catch (e) {
      appLog.w('choose-dailies', 'could not reorder: ${e.runtimeType}');
    }
  }

  Widget _row(
    BuildContext context,
    GameMode m, {
    required int index,
    required int count,
    required List<GameMode> chosen,
    required int level,
  }) {
    final c = Theme.of(context).colorScheme;
    final tones = tonesOf(context);
    final lang = appState.lang;
    final streak = appState.dailyStreakFor(lang, m);
    final open = isOpen(m, level);
    final dim = c.onSurface.withValues(alpha: dimAlpha);
    final on = chosen.contains(m);
    // the mode's line is of free play: a daily has its tries (the mastermind
    // has no limit in free play, and 6 tries in its daily)
    final about = m.endless
        ? '${m.sub.split(' · ').first} · ${tr.homeTries(dailyTriesOf(m))}'
        : m.sub;
    final sub = !open
        ? tr.homeNotOpenYet(about)
        : on
        ? (streak > 0 ? tr.homeWithStreak(about, streak) : about)
        : (streak > 0 ? tr.homeHiddenStreak(streak) : tr.homeHidden);
    final play = this.play;
    final first = index == 0;
    final last = index == count - 1;
    // the handle shows only when today follows the order
    final handle = appState.todaySort == TodaySort.mine;
    // rows of one group: 2 px apart, round outer corners, near-square inner ones
    const outer = Radius.circular(radiusContainer);
    const inner = Radius.circular(4);

    return Container(
      key: ValueKey('daily-row-${m.name}'),
      margin: EdgeInsets.fromLTRB(
        pageMargin,
        0,
        pageMargin,
        last ? pageMargin : 2,
      ),
      padding: EdgeInsets.fromLTRB(handle ? 4 : 16, 12, 16, 12),
      decoration: BoxDecoration(
        color: tones.s1,
        borderRadius: BorderRadius.only(
          topLeft: first ? outer : inner,
          topRight: first ? outer : inner,
          bottomLeft: last ? outer : inner,
          bottomRight: last ? outer : inner,
        ),
      ),
      child: Row(
        children: [
          if (handle) ...[
            ReorderableDragStartListener(
              index: index,
              child: Semantics(
                label: tr.homeMoveMode(m.label),
                child: SizedBox(
                  width: 32,
                  height: 40,
                  child: Icon(Icons.drag_indicator, size: 22, color: dim),
                ),
              ),
            ),
            const SizedBox(width: 4),
          ],
          TonalTile(modeIconName(m), color: open ? c.primary : dim),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  m.label,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                    color: open ? c.onSurface : dim,
                  ),
                ),
                Text(
                  sub,
                  style: TextStyle(fontSize: 13, height: 1.4, color: dim),
                ),
              ],
            ),
          ),
          if (open && !on && play != null)
            TextButton(
              key: ValueKey('daily-play-${m.name}'),
              onPressed: () => _play(context, play, m),
              child: Text(
                tr.homePlayArrow,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          if (open)
            Semantics(
              label: m.label,
              child: Switch(
                key: ValueKey('daily-switch-${m.name}'),
                value: on,
                onChanged: (v) => _toggle(context, m, v, chosen: chosen),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _play(
    BuildContext context,
    Future<void> Function(GameMode) play,
    GameMode m,
  ) async {
    try {
      Navigator.pop(context);
      await play(m);
    } catch (e) {
      appLog.w('choose-dailies', 'could not play the daily: ${e.runtimeType}');
    }
  }

  void _toggle(
    BuildContext context,
    GameMode m,
    bool on, {
    required List<GameMode> chosen,
  }) {
    try {
      if (!on && chosen.length <= 1) {
        showToast(context, tr.homeKeepOne);
        return;
      }
      appState.chooseDaily(appState.lang, m, on: on);
    } catch (e) {
      appLog.w(
        'choose-dailies',
        'could not switch the daily: ${e.runtimeType}',
      );
    }
  }
}
