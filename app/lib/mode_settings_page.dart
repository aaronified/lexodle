import 'package:flutter/material.dart';

import 'app_log.dart';
import 'daily.dart';
import 'difficulty.dart';
import 'equations.dart';
import 'geography.dart';
import 'ladder.dart';
import 'main.dart';
import 'mode_filter.dart';
import 'modes.dart';
import 'page_sheet.dart';
import 'stepper_choice.dart';
import 'store.dart' show Helper;
import 'ui.dart';
import 'ui_kit.dart';
import 'words.dart';

/// The modes the player has opened, in the swipe's order.
List<GameMode> openedModes() => [
  for (final m in GameMode.loopFor(appState.lang))
    if (isOpen(m, appState.level)) m,
];

/// The modes whose free play settings can be changed here: every opened mode.
List<GameMode> knownModes() => openedModes();

/// What the daily of [m] always uses, from the daily's own constants.
String dailySettingsOf(GameMode m) {
  switch (m) {
    case GameMode.equations:
      return '$equationDailyLength tiles, $equationDailyTries tries';
    case GameMode.lockdown:
      return '$dailyLength letters, $lockdownTries tries, $dailyHearts hearts';
    case GameMode.quartet:
    case GameMode.relay:
      return '$dailyLength letters, ${dailyTriesOf(m)} tries, '
          '$dailyShare% shared';
    default:
      return '$dailyLength letters, ${dailyTriesOf(m)} tries';
  }
}

/// The labels of [modes], with commas alone: "classic, quartet, relay race".
/// An "and" would push the line of the classic note onto a third one.
String _named(List<GameMode> modes) =>
    [for (final m in modes) m.label].join(', ');

/// Which settings of [mode] are one setting with other modes, and which modes
/// those are: the word length is one for every word mode, the tries one for
/// classic, quartet, relay race and geography, and the shared letters one for
/// quartet and relay race. It never names a locked mode, and leaves out a
/// setting no other open mode shares.
String sharedNote(GameMode mode) {
  final open = openedModes();
  final tries = [
    for (final m in open)
      if (m == GameMode.classic || m.multi || m == GameMode.themed) m,
  ];
  final share = [
    for (final m in open)
      if (m.multi) m,
  ];
  final parts = [
    'length: all word modes',
    if (tries.contains(mode) && tries.length > 1) 'tries: ${_named(tries)}',
    if (share.contains(mode) && share.length > 1) 'letters: ${_named(share)}',
  ];
  return 'same ${parts.join(' · ')}';
}

/// The word draws in one short line each, to fit the page on one screen.
const _drawSub = {
  Draw.sigmoid: 'common words evenly',
  Draw.equal: 'rare words as likely',
  Draw.frequency: 'common words more often',
};

/// The helpers in one short line each.
const _helperSub = {
  Helper.off: 'nothing until the end',
  Helper.skill: 'skill after each guess',
  Helper.skillLuck: 'skill, luck per guess',
  Helper.full: 'skill, luck, words left',
};

/// What the greyed helper says in [mode], where it is not shown.
String helperOffNote(GameMode mode) => 'classic + lockdown only';

/// The shared letters of quartet and relay race as a [DotSlider]: 0 to
/// [maxShare] percent in steps of 5, low to high. With [hints] the chosen stop
/// says in a word what it means (the mode settings page); without, a note
/// under it does (the game modes popup).
Widget shareSlider({required bool hints}) => DotSlider<int>(
  key: const ValueKey('share-slider'),
  title: 'shared letters',
  items: [
    for (var p = 0; p <= maxShare; p += 5)
      (
        p,
        '$p%',
        !hints
            ? ''
            : p == 0
            ? 'never a shared letter'
            : 'may share a letter',
      ),
  ],
  selected: ((appState.share / 5).round() * 5).clamp(0, maxShare),
  onChanged: (p) => appState.setup(share: p),
);

/// Free play settings of one mode at a time, chosen by a row of pills. It edits
/// the chosen mode without making it the mode in view. The tries, length,
/// helper and shared letters are one setting for the app, so a change shows in
/// every mode that uses it.
class ModeSettingsPage extends StatefulWidget {
  const ModeSettingsPage({super.key});

  @override
  State<ModeSettingsPage> createState() => _ModeSettingsPageState();
}

class _ModeSettingsPageState extends State<ModeSettingsPage> {
  List<Language>? _langs = WordBank.loadedLanguages;
  GameMode? _picked;

  @override
  void initState() {
    super.initState();
    if (_langs == null) {
      try {
        WordBank.languages().then(
          (l) {
            if (mounted) setState(() => _langs = l);
          },
          onError: (Object e) => appLog.w(
            'modeset',
            'could not load the languages ${e.runtimeType}',
          ),
        );
      } catch (e) {
        appLog.w('modeset', 'could not load the languages ${e.runtimeType}');
      }
    }
  }

  static bool _noHelper(GameMode m) =>
      m.multi || m == GameMode.blind || m == GameMode.themed;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return PageSheet(
      title: 'mode settings',
      // one button opens what the daily always uses, as a sheet of its own
      trailing: [
        IconButton(
          key: const ValueKey('mode-settings-daily-info'),
          tooltip: 'what the daily uses',
          icon: TablerIcon('info-circle', size: 24, color: c.onSurface),
          onPressed: () => showDailyInfo(context),
        ),
      ],
      child: ListenableBuilder(
        listenable: appState,
        builder: (context, _) {
          final known = knownModes();
          final mode = known.contains(_picked)
              ? _picked!
              : (known.isEmpty ? null : known.first);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
            children: [
              if (mode == null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(2, 28, 2, 0),
                  child: Text(
                    'open a mode to change its settings here',
                    style: _note(c),
                  ),
                )
              else ...[
                ModeFilter(
                  showAll: false,
                  compact: true,
                  modes: known,
                  selected: mode,
                  onSelect: (m) => setState(() => _picked = m),
                ),
                _settings(c, mode),
              ],
            ],
          );
        },
      ),
    );
  }

  TextStyle _note(ColorScheme c) =>
      TextStyle(fontSize: 13, color: c.onSurface.withValues(alpha: dimAlpha));

  Widget _settings(ColorScheme c, GameMode mode) {
    final langs = _langs;
    final lang = langs?.firstWhere(
      (l) => l.code == appState.lang,
      orElse: () => langs.first,
    );
    final length = lang == null
        ? appState.length
        : lang.lengths.contains(appState.length)
        ? appState.length
        : lang.lengths.first;
    final draw = appState.drawOf(mode);
    // the note is three lines in quartet and relay race: their gaps and grid
    // cells are smaller, so they still fit a 360x640 phone without scrolling
    final gap = SizedBox(height: mode.multi ? 2 : 4);
    return Column(
      key: ValueKey('settings-${mode.name}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (mode != GameMode.equations)
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 2, 2, 0),
            child: Text(
              sharedNote(mode),
              key: const ValueKey('shared-note'),
              style: TextStyle(
                fontSize: captionSize,
                height: 1.25,
                letterSpacing: 0,
                color: c.onSurface.withValues(alpha: dimAlpha),
              ),
            ),
          ),
        gap,
        if (mode.multi) ...[
          // a number, so the dot slider: 0 to 30% in steps of 5, low to high
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: shareSlider(hints: true),
          ),
          gap,
        ],
        if (mode == GameMode.mastermind) ...[
          StepperChoice<bool>(
            key: const ValueKey('largest-choice'),
            compact: true,
            caption: 'pool choice',
            semanticLabel: 'pool choice',
            items: const [
              (false, 'random', 'bigger pools likelier'),
              (true, 'largest', 'always the biggest pool'),
            ],
            selected: appState.mastermindLargest,
            onChanged: (on) => appState.setup(mastermindLargest: on),
          ),
          gap,
        ],
        if (lang != null) _difficulty(mode, lang, length),
        if (!mode.endless && !mode.isEquations) ...[
          gap,
          StepperChoice<Draw>(
            key: ValueKey(
              mode == GameMode.themed ? 'draw-stepper-themed' : 'draw-stepper',
            ),
            compact: true,
            caption: 'word draw',
            semanticLabel: 'word draw',
            items: mode == GameMode.themed
                ? const [
                    (Draw.sigmoid, 'well known', 'known places evenly'),
                    (Draw.equal, 'all places', 'all equally likely'),
                  ]
                : [for (final d in Draw.values) (d, d.label, _drawSub[d])],
            selected: mode == GameMode.themed && draw == Draw.frequency
                ? Draw.sigmoid
                : draw,
            onChanged: (d) => appState.setDrawOf(mode, d),
          ),
          gap,
          if (mode == GameMode.blind)
            StepperChoice<bool>(
              key: const ValueKey('assist-choice'),
              compact: true,
              caption: 'colour logic',
              semanticLabel: 'colour logic',
              items: const [
                (true, 'on', 'marks what is settled'),
                (false, 'off', 'you mark everything'),
              ],
              selected: appState.blindAssist,
              onChanged: (on) => appState.setup(blindAssist: on),
            )
          else if (mode.multi)
            // quartet and relay race have no helper: one dim line says so,
            // in place of a greyed slider that does nothing
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 0, 2, 0),
              child: Text(
                'helper · ${helperOffNote(mode)}',
                key: const ValueKey('helper-off-note'),
                style: TextStyle(
                  fontSize: captionSize,
                  height: 1.25,
                  color: c.onSurface.withValues(alpha: dimAlpha),
                ),
              ),
            )
          else
            // the helper only shows in classic and lockdown, so in geography
            // it is greyed out and out of reach, as in the game modes popup
            Opacity(
              key: const ValueKey('helper-fade'),
              opacity: _noHelper(mode) ? .38 : 1,
              child: AbsorbPointer(
                absorbing: _noHelper(mode),
                child: ExcludeFocus(
                  excluding: _noHelper(mode),
                  child: StepperChoice<Helper>(
                    key: const ValueKey('helper-stepper'),
                    compact: true,
                    caption: 'helper',
                    semanticLabel: 'helper',
                    // greyed out: the line under it says why
                    items: [
                      for (final h in Helper.values)
                        (
                          h,
                          h.label,
                          _noHelper(mode) ? helperOffNote(mode) : _helperSub[h],
                        ),
                    ],
                    selected: appState.helper,
                    onChanged: (h) => appState.setup(helper: h),
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _difficulty(GameMode mode, Language lang, int length) {
    switch (mode) {
      case GameMode.equations:
        return DifficultyMatrix(
          compact: true,
          key: const ValueKey('equations-matrix'),
          levels: equationTriesLevels,
          tries: appState.eqTries,
          length: appState.eqLength,
          lengths: equationLengths,
          lengthUnit: 'tiles',
          noun: 'equations',
          nounOne: 'equation',
          available: Equations.counts[appState.eqLength],
          onChanged: (t, n) => appState.setup(eqTries: t, eqLength: n),
        );
      case GameMode.mastermind:
        return DifficultyMatrix(
          compact: true,
          key: const ValueKey('mastermind-matrix'),
          tries: 0,
          levels: const [('endless', 0)],
          length: length,
          lengths: lang.lengths,
          available: lang.counts[length],
          onChanged: (_, n) => appState.setup(length: n),
        );
      case GameMode.blind:
        return DifficultyMatrix(
          compact: true,
          key: const ValueKey('blind-matrix'),
          tries: appState.blindTries,
          levels: blindTriesLevels,
          length: length,
          lengths: lang.lengths,
          available: lang.counts[length],
          onChanged: (t, n) => appState.setup(blindTries: t, length: n),
        );
      case GameMode.lockdown:
        return DifficultyMatrix(
          compact: true,
          key: const ValueKey('hearts-matrix'),
          tries: appState.hearts,
          levels: [for (final (name, n) in lockdownHearts) (name, n)],
          unit: ('heart', 'hearts'),
          extra: '$lockdownTries tries, ',
          length: length,
          lengths: lang.lengths,
          available: lang.counts[length],
          onChanged: (h, n) => appState.setup(hearts: h, length: n),
        );
      default:
        final themed = mode == GameMode.themed;
        return DifficultyMatrix(
          compact: true,
          cellHeight: mode.multi ? 22 : null,
          tries: appState.tries,
          // a quartet and a relay race add tries, as the game does (triesFor)
          extra: mode.multi ? '+${mode.extraTries} tries, ' : '',
          length: length,
          lengths: themed
              ? [
                  for (final n in lang.lengths)
                    if (Geography.counts.isEmpty ||
                        Geography.counts.containsKey(n))
                      n,
                ]
              : lang.lengths,
          noun: themed ? 'place names' : 'words',
          nounOne: themed ? 'place name' : 'word',
          available: themed ? Geography.counts[length] : lang.counts[length],
          onChanged: (t, n) => appState.setup(tries: t, length: n),
        );
    }
  }
}

/// Opens what each daily always uses, as a sheet of its own on top of the page.
void showDailyInfo(BuildContext context) {
  try {
    Navigator.of(context)
        .push(PageSheetRoute<void>(builder: (_) => const DailyInfoSheet()));
  } catch (e) {
    appLog.w('modeset', 'could not open the daily info ${e.runtimeType}');
  }
}

/// The note that the mode settings change free play only, and the settings
/// each daily always uses, from the daily's own constants.
class DailyInfoSheet extends StatelessWidget {
  const DailyInfoSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return PageSheet(
      title: 'the daily',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 0, 2, 12),
            child: Text(
              'these settings change free play only: the daily never changes. '
              'it is the same for everyone, and always uses:',
              style: TextStyle(
                fontSize: 13,
                color: c.onSurface.withValues(alpha: dimAlpha),
              ),
            ),
          ),
          GroupedList(
            rows: [
              for (final m in openedModes())
                GroupRow(
                  key: ValueKey('daily-row-${m.name}'),
                  title: Text(m.label),
                  trailing: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 200),
                    child: Text(dailySettingsOf(m), textAlign: TextAlign.right),
                  ),
                  chevron: false,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
