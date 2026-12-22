import 'package:flutter/material.dart';

import 'motion.dart';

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
}) => showModalBottomSheet<void>(
  context: context,
  sheetAnimationStyle: sheetMotion(context),
  isScrollControlled: true,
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
      padding: const EdgeInsets.symmetric(horizontal: 19, vertical: 4),
      child: Text(
        t,
        style: TextStyle(fontSize: captionSize, letterSpacing: 1.2, color: dim),
      ),
    );
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(19, 8, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    tr.homeChooseDailies,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: tr.gameClose,
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(19, 0, 19, 12),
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
      padding: const EdgeInsets.fromLTRB(19, 4, 19, 12),
      child: SegmentedButton<TodaySort>(
        key: const ValueKey('sort'),
        showSelectedIcon: false,
        // a narrow padding, so the four labels fit one row on a small phone
        style: SegmentedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 4),
        ),
        segments: [
          for (final s in TodaySort.values)
            ButtonSegment(
              value: s,
              // a label too wide for its segment shrinks, not cut off
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  s.label,
                  key: ValueKey('sort-${s.name}'),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.fade,
                ),
              ),
            ),
        ],
        selected: {appState.todaySort},
        onSelectionChanged: (picked) {
          try {
            if (picked.isEmpty) return;
            appState.setTodaySort(picked.first);
          } catch (e) {
            appLog.w(
              'choose-dailies',
              'could not set the sort: ${e.runtimeType}',
            );
          }
        },
      ),
    );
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
    final text = Theme.of(context).textTheme;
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
      margin: EdgeInsets.only(bottom: last ? 0 : 2),
      padding: EdgeInsets.fromLTRB(handle ? 4 : 16, 12, 12, 12),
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
                    fontWeight: FontWeight.bold,
                    color: open ? c.onSurface : dim,
                  ),
                ),
                Text(sub, style: text.bodySmall?.copyWith(color: dim)),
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
