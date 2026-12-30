import 'package:flutter/material.dart';

import 'app_log.dart';
import 'l10n/tr.dart';
import 'logic.dart' show Mark;
import 'main.dart';
import 'modes.dart';
import 'settings_popup.dart';
import 'ui.dart';
import 'ui_kit.dart';

/// The modes, in the order of a swipe (themed last).
List<GameMode> get _modes => [
  for (final m in GameMode.loopFor('en'))
    // (the rows of liar and blitz stay whole: there are few, and they are
    // tapped or gone in a moment)
    if (m.scored) m,
];

/// What the squish row of the settings says: off, all modes, up to two named,
/// or how many.
String squishSummary() {
  final on = _modes.where(appState.squishIn).toList();
  if (on.isEmpty) return tr.settingsOff;
  if (on.length == _modes.length) return tr.settingsSquishAll;
  if (on.length < 3) return on.map((m) => m.label).join(', ');
  return tr.settingsSquishCount(on.length);
}

/// The popup of "squish past rows": a switch for each mode, under the boards of
/// the one last switched.
class SquishPopup extends StatefulWidget {
  const SquishPopup({super.key});

  @override
  State<SquishPopup> createState() => _SquishPopupState();
}

class _SquishPopupState extends State<SquishPopup> {
  GameMode _shown = GameMode.quartet;

  void _set(GameMode m, bool on) {
    try {
      appState.setSquishIn(m, on);
      setState(() => _shown = m);
    } catch (e) {
      appLog.w('settings', 'squish not set ${e.runtimeType}');
    }
  }

  /// One or two boards of the mode on show, past rows thin or full.
  Widget _preview(ColorScheme c) {
    final thin = appState.squishIn(_shown);
    Widget board(List<Mark> marks) {
      Widget row(double h, List<Mark> m) => Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Row(
          children: [
            for (var i = 0; i < 5; i++)
              Expanded(
                child: Container(
                  height: h,
                  margin: EdgeInsets.only(right: i < 4 ? 3 : 0),
                  decoration: BoxDecoration(
                    // (the tiles' own colours: outlineVariant is a solid
                    // edge under high contrast, not an empty cell)
                    color: markColors(c, i < m.length ? m[i] : Mark.absent).$1,
                    borderRadius: BorderRadius.circular(2),
                  ),
                  child: i < m.length ? TileMark.onChip(c, m[i], 15) : null,
                ),
              ),
          ],
        ),
      );
      final h = thin ? 15.0 : 26.0;
      return Column(
        children: [
          row(h, marks),
          row(h, marks.reversed.toList()),
          row(26, const []),
        ],
      );
    }

    const g = Mark.correct, y = Mark.present, n = Mark.absent;
    // the modes with more than one board show two
    final two = _shown.boards > 1;
    return FlatCard(
      key: const ValueKey('squish-preview'),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: LayoutBuilder(
            builder: (context, box) {
              final w = box.maxWidth * .46;
              return ExcludeSemantics(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 10,
                  children: [
                    SizedBox(width: w, child: board(const [g, n, y, n, n])),
                    if (two)
                      SizedBox(width: w, child: board(const [y, n, n, g, n])),
                  ],
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: OneLine(
            thin
                ? tr.settingsSquishThin(_shown.label)
                : tr.settingsSquishFull(_shown.label),
            key: const ValueKey('squish-caption'),
            alignment: Alignment.center,
            style: TextStyle(fontSize: captionSize, color: c.onSurfaceVariant),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: appState, builder: (context, _) => _body());

  Widget _body() {
    final c = Theme.of(context).colorScheme;
    // on a short screen (a phone on its side) a preview that stayed in place
    // would leave the switches no room: it scrolls with them
    final pinned = MediaQuery.sizeOf(context).height >= 560;
    return SettingsPopup(
      title: tr.settingsSquish,
      header: pinned ? _preview(c) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!pinned) ...[_preview(c), const SizedBox(height: 10)],
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: OneLine(
              tr.settingsSquishLede,
              style: TextStyle(
                fontSize: captionSize,
                color: c.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 10),
          GroupedList(
            rows: [
              for (final m in _modes)
                GroupRow(
                  title: Text(m.label),
                  trailing: Switch(
                    key: ValueKey('squish-switch-${m.name}'),
                    value: appState.squishIn(m),
                    onChanged: (on) => _set(m, on),
                  ),
                  onTap: () => _set(m, !appState.squishIn(m)),
                  chevron: false,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
