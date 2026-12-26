import 'package:flutter/material.dart';

import 'app_log.dart';
import 'main.dart';
import 'page_sheet.dart';
import 'reminders.dart';
import 'sheet_language.dart';
import 'tonal.dart';
import 'ui.dart';
import 'l10n/tr.dart';

/// Opens a time picker; tests replace it.
typedef TimePick = Future<TimeOfDay?> Function(BuildContext, TimeOfDay);

Future<TimeOfDay?> _nativePick(BuildContext context, TimeOfDay initial) =>
    showTimePicker(context: context, initialTime: initial);

/// The reminders: a switch, the time of day, and the weekdays. The dailies it is
/// about are the ones chosen on Today. On the web and the desktop there is
/// nothing to schedule with, and the page says so.
class RemindersPage extends StatefulWidget {
  const RemindersPage({super.key, this.pickTime = _nativePick});
  final TimePick pickTime;

  @override
  State<RemindersPage> createState() => _RemindersPageState();
}

class _RemindersPageState extends State<RemindersPage> {
  var _denied = false;
  var _sample = 0;

  /// The language the reminders are for: the top bar's pill.
  String get _lang => sheetLanguage.selected;

  static List<String> get _days => [
    tr.helpDay1,
    tr.helpDay2,
    tr.helpDay3,
    tr.helpDay4,
    tr.helpDay5,
    tr.helpDay6,
    tr.helpDay7,
  ];

  static List<String> get _shortDays => [
    tr.helpDayShort1,
    tr.helpDayShort2,
    tr.helpDayShort3,
    tr.helpDayShort4,
    tr.helpDayShort5,
    tr.helpDayShort6,
    tr.helpDayShort7,
  ];

  Future<void> _switch(bool on) async {
    try {
      if (!on) {
        setState(() => _denied = false);
        appState.setRemindersOf(
          _lang,
          appState.remindersOf(_lang).copyWith(on: false),
        );
        return;
      }
      final ok = await Reminders.askPermission();
      if (!mounted) return;
      setState(() => _denied = !ok);
      appState.setRemindersOf(
        _lang,
        appState.remindersOf(_lang).copyWith(on: ok),
      );
    } catch (e) {
      appLog.w('reminders', 'switch failed ${e.runtimeType}');
    }
  }

  /// Picks a time; [i] is the reminder, or null for the "open" notification.
  Future<void> _time(int? i) async {
    try {
      final r = appState.remindersOf(_lang);
      final now = i == null ? r.availableMinutes : r.reminders[i].minutes;
      final t = await widget.pickTime(
        context,
        TimeOfDay(hour: now ~/ 60, minute: now % 60),
      );
      if (t == null) return;
      final m = t.hour * 60 + t.minute;
      appState.setRemindersOf(
        _lang,
        i == null
            ? r.copyWith(availableMinutes: m)
            : r.withReminder(i, r.reminders[i].copyWith(minutes: m)),
      );
    } catch (e) {
      appLog.w('reminders', 'time failed ${e.runtimeType}');
    }
  }

  void _day(int i, int weekday) {
    try {
      final r = appState.remindersOf(_lang);
      final days = {...r.reminders[i].days};
      if (!days.remove(weekday)) {
        days.add(weekday);
      } else if (days.isEmpty) {
        return; // one day stays
      }
      appState.setRemindersOf(
        _lang,
        r.withReminder(i, r.reminders[i].copyWith(days: days)),
      );
    } catch (e) {
      appLog.w('reminders', 'day failed ${e.runtimeType}');
    }
  }

  void _add() {
    try {
      final r = appState.remindersOf(_lang);
      if (r.reminders.length >= ReminderSettings.maxReminders) return;
      appState.setRemindersOf(
        _lang,
        r.copyWith(
          reminders: [
            ...r.reminders,
            const ReminderTime(minutes: 12 * 60),
          ],
        ),
      );
    } catch (e) {
      appLog.w('reminders', 'add failed ${e.runtimeType}');
    }
  }

  void _remove(int i) {
    try {
      final r = appState.remindersOf(_lang);
      if (i == 0 || i >= r.reminders.length) return; // the first stays
      appState.setRemindersOf(
        _lang,
        r.copyWith(
          reminders: [
            for (var k = 0; k < r.reminders.length; k++)
              if (k != i) r.reminders[k],
          ],
        ),
      );
    } catch (e) {
      appLog.w('reminders', 'remove failed ${e.runtimeType}');
    }
  }

  void _available(bool on) {
    try {
      appState.setRemindersOf(
        _lang,
        appState.remindersOf(_lang).copyWith(available: on),
      );
    } catch (e) {
      appLog.w('reminders', 'switch failed ${e.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return SheetLanguageScope(
      all: false,
      child: PageSheet(
        title: tr.settingsReminders,
        child: ListenableBuilder(
          listenable: Listenable.merge([appState, sheetLanguage]),
          builder: (context, _) {
            if (!Reminders.supported) {
              return ListView(
                padding: const EdgeInsets.fromLTRB(
                  pageMargin,
                  0,
                  pageMargin,
                  32,
                ),
                children: [
                  Text(
                    tr.helpRemindUnsupported,
                    key: const ValueKey('reminders-unsupported'),
                  ),
                ],
              );
            }
            final r = appState.remindersOf(_lang);
            return ListView(
              padding: const EdgeInsets.fromLTRB(pageMargin, 0, pageMargin, 32),
              children: [
                SwitchListTile(
                  key: const ValueKey('reminders-switch'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr.helpRemindMe),
                  subtitle: Text(tr.helpRemindMeHint),
                  value: r.on,
                  onChanged: _switch,
                ),
                if (_denied)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      tr.helpRemindDenied,
                      key: const ValueKey('reminders-denied'),
                      style: TextStyle(color: c.error),
                    ),
                  ),
                if (r.on) ..._controls(c, r),
              ],
            );
          },
        ),
      ),
    );
  }

  List<Widget> _controls(ColorScheme c, ReminderSettings r) {
    final names = [
      for (final m in appState.dailiesOf(_lang)) m.label.toLowerCase(),
    ];
    final top = appState.dailiesOf(_lang).first;
    final text = nudgeText(
      _sample,
      top.label.toLowerCase(),
      appState.dailyStreakFor(_lang, top),
      names.length - 1,
    );
    return [
      SwitchListTile(
        key: const ValueKey('reminders-available-switch'),
        contentPadding: EdgeInsets.zero,
        title: Text(tr.helpRemindOpenSwitch),
        subtitle: Text(tr.helpRemindOpenHint),
        value: r.available,
        onChanged: _available,
      ),
      if (r.available)
        _card(
          context,
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 8,
            children: [
              Text(
                _hhmm(r.availableMinutes),
                key: const ValueKey('reminders-available-time'),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              _button(
                context,
                const ValueKey('reminders-available-change-time'),
                tr.helpRemindChangeTime,
                () => _time(null),
              ),
            ],
          ),
        ),
      const SizedBox(height: 16),
      _card(
        context,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr.helpRemindAbout,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              names.join(', '),
              key: const ValueKey('reminders-dailies'),
              style: TextStyle(color: c.onSurface.withValues(alpha: dimAlpha)),
            ),
            const SizedBox(height: 4),
            Text(
              tr.helpRemindChosen,
              style: TextStyle(
                fontSize: captionSize,
                color: c.onSurface.withValues(alpha: dimAlpha),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      Caption(tr.helpRemindNudge),
      for (var i = 0; i < r.reminders.length; i++) ...[
        const SizedBox(height: 8),
        _card(
          context,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                runSpacing: 8,
                children: [
                  Text(
                    _hhmm(r.reminders[i].minutes),
                    key: ValueKey('reminders-time-$i'),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _button(
                        context,
                        ValueKey('reminders-change-time-$i'),
                        tr.helpRemindChangeTime,
                        () => _time(i),
                      ),
                      if (i > 0) ...[
                        _button(
                          context,
                          ValueKey('reminders-remove-$i'),
                          tr.helpRemindRemove,
                          () => _remove(i),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  for (var d = 1; d <= 7; d++) ...[
                    if (d > 1) const SizedBox(width: 4),
                    Expanded(
                      child: _dayButton(
                        context,
                        c,
                        i,
                        d,
                        r.reminders[i].days.contains(d),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ],
      if (r.reminders.length < ReminderSettings.maxReminders) ...[
        const SizedBox(height: 8),
        _button(
          context,
          const ValueKey('reminders-add'),
          tr.helpRemindAdd,
          _add,
        ),
      ],
      const SizedBox(height: 16),
      Caption(tr.helpRemindSample),
      const SizedBox(height: 8),
      _card(
        context,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              text.$1,
              key: const ValueKey('reminders-sample-title'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 2),
            Text(
              text.$2,
              style: TextStyle(color: c.onSurface.withValues(alpha: dimAlpha)),
            ),
          ],
        ),
      ),
      const SizedBox(height: 8),
      _button(
        context,
        const ValueKey('reminders-another'),
        tr.helpRemindAnother,
        () => setState(() => _sample++),
      ),
      const SizedBox(height: 8),
      Text(
        tr.helpRemindLines(nudgeLines.length),
        style: TextStyle(
          fontSize: captionSize,
          color: c.onSurface.withValues(alpha: dimAlpha),
        ),
      ),
    ];
  }

  String _hhmm(int m) =>
      '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

  Widget _card(BuildContext context, Widget child) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: tonesOf(context).s1,
      borderRadius: BorderRadius.circular(radiusContainer),
    ),
    child: child,
  );

  /// A control inside a card: one shade up.
  Widget _button(
    BuildContext context,
    Key key,
    String label,
    VoidCallback onTap,
  ) => Material(
    color: tonesOf(context).s2,
    borderRadius: BorderRadius.circular(radiusElement),
    child: InkWell(
      key: key,
      borderRadius: BorderRadius.circular(radiusElement),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        child: Text(label),
      ),
    ),
  );

  Widget _dayButton(
    BuildContext context,
    ColorScheme c,
    int index,
    int weekday,
    bool on,
  ) => Semantics(
    button: true,
    selected: on,
    label: _days[weekday - 1],
    excludeSemantics: true,
    child: Material(
      color: on ? c.secondaryContainer : tonesOf(context).s2,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        key: ValueKey('reminders-day-$index-$weekday'),
        borderRadius: BorderRadius.circular(6),
        onTap: () => _day(index, weekday),
        child: Container(
          height: 44,
          alignment: Alignment.center,
          child: Text(
            _shortDays[weekday - 1],
            maxLines: 1,
            style: TextStyle(
              fontSize: captionSize,
              color: on ? c.onSecondaryContainer : c.onSurface,
              fontWeight: on ? FontWeight.bold : null,
            ),
          ),
        ),
      ),
    ),
  );
}
