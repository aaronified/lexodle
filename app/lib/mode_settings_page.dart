import 'package:flutter/material.dart';

import 'app_log.dart';
import 'daily.dart';
import 'blitz_page.dart' show blitzSetup;
import 'difficulty.dart';
import 'equations.dart';
import 'geography.dart';
import 'ladder.dart';
import 'main.dart';
import 'mode_filter.dart';
import 'modes.dart';
import 'packs.dart';
import 'page_sheet.dart';
import 'stepper_choice.dart';
import 'store.dart' show Helper;
import 'ui.dart';
import 'ui_kit.dart';
import 'words.dart';
import 'l10n/tr.dart';

/// The modes the player has opened, in the swipe's order.
List<GameMode> openedModes() => [
  for (final m in playableModes(appState.lang))
    if (m == GameMode.afterDark || isOpen(m, appState.level)) m,
];

/// The modes whose free play settings can be changed here: every opened mode.
List<GameMode> knownModes() => openedModes();

/// What the daily of [m] always uses, from the daily's own constants.
String dailySettingsOf(GameMode m) {
  switch (m) {
    case GameMode.equations:
      return tr.homeDailyTiles(equationDailyLength, equationDailyTries);
    case GameMode.lockdown:
      return tr.homeDailyHearts(dailyLength, lockdownTries, dailyHearts);
    case GameMode.liar:
      return tr.liarDaily(dailyLength);
    case GameMode.blitz:
      return tr.blitzDaily(dailyLength);
    case GameMode.duo:
    case GameMode.quartet:
    case GameMode.relay:
      return tr.homeDailyShared(dailyLength, dailyTriesOf(m), dailyShare);
    default:
      return tr.homeDailyPlain(dailyLength, dailyTriesOf(m));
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
      if (m == GameMode.classic ||
          m.multi ||
          m == GameMode.themed ||
          m == GameMode.afterDark)
        m,
  ];
  final share = [
    for (final m in open)
      if (m.multi) m,
  ];
  final parts = [
    tr.homeSharedLength,
    if (tries.contains(mode) && tries.length > 1)
      tr.homeSharedTries(_named(tries)),
    if (share.contains(mode) && share.length > 1)
      tr.homeSharedShare(_named(share)),
  ];
  return tr.homeSharedNote(parts.join(' · '));
}

/// The word draws in one short line each, to fit the page on one screen.
String _drawSub(Draw d) => switch (d) {
  Draw.sigmoid => tr.homeDrawSigmoidShort,
  Draw.equal => tr.homeDrawEqualShort,
  Draw.frequency => tr.homeDrawFrequencyShort,
};

/// A helper's name, as shown.
String helperName(Helper h) => switch (h) {
  Helper.off => tr.homeHelperOff,
  Helper.skill => tr.homeHelperSkill,
  Helper.skillLuck => tr.homeHelperSkillLuck,
  Helper.full => tr.homeHelperFull,
};

/// The helpers in one short line each.
String _helperSub(Helper h) => switch (h) {
  Helper.off => tr.homeHelperOffSub,
  Helper.skill => tr.homeHelperSkillSub,
  Helper.skillLuck => tr.homeHelperSkillLuckSub,
  Helper.full => tr.homeHelperFullSub,
};

/// What the greyed helper says in [mode], where it is not shown.
String helperOffNote(GameMode mode) => tr.homeHelperOnly;

/// The shared letters of quartet and relay race as a [DotSlider]: 0 to
/// [maxShare] percent in steps of 5, low to high. With [hints] the chosen stop
/// says in a word what it means (the mode settings page); without, a note
/// under it does (the game modes popup).
Widget shareSlider({required bool hints}) => DotSlider<int>(
  key: const ValueKey('share-slider'),
  id: 'shared letters',
  title: tr.homeSharedLetters,
  items: [
    for (var p = 0; p <= maxShare; p += 5)
      (
        p,
        '$p%',
        !hints
            ? ''
            : p == 0
            ? tr.homeShareNever
            : tr.homeShareMay,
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
      m.multi || m.added || m == GameMode.blind || m == GameMode.themed;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return PageSheet(
      title: tr.homeModeSettings,
      // one button opens what the daily always uses, as a sheet of its own
      trailing: [
        IconButton(
          key: const ValueKey('mode-settings-daily-info'),
          tooltip: tr.homeDailyUses,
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
            padding: const EdgeInsets.fromLTRB(pageMargin, 0, pageMargin, 0),
            children: [
              if (mode == null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(2, 28, 2, 0),
                  child: Text(tr.homeOpenAMode, style: _note(c)),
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
            caption: tr.homePoolChoice,
            semanticLabel: tr.homePoolChoice,
            items: [
              (false, tr.homePoolRandom, tr.homePoolRandomSub),
              (true, tr.homePoolLargest, tr.homePoolLargestSub),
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
            caption: tr.homeWordDraw,
            semanticLabel: tr.homeWordDraw,
            items: mode == GameMode.themed
                ? [
                    (
                      Draw.sigmoid,
                      tr.homeDrawWellKnown,
                      tr.homePlacesKnownShort,
                    ),
                    (Draw.equal, tr.homeDrawAllPlaces, tr.homePlacesAllShort),
                  ]
                : [for (final d in Draw.values) (d, d.label, _drawSub(d))],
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
              caption: tr.homeColourLogic,
              semanticLabel: tr.homeColourLogic,
              items: [
                (true, tr.settingsOn, tr.homeAssistOnSub),
                (false, tr.settingsOff, tr.homeAssistOffSub),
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
                '${tr.homeHelper} · ${helperOffNote(mode)}',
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
            KeyedSubtree(
              key: const ValueKey('helper-fade'),
              child: AbsorbPointer(
                absorbing: _noHelper(mode),
                child: ExcludeFocus(
                  excluding: _noHelper(mode),
                  child: StepperChoice<Helper>(
                    key: const ValueKey('helper-stepper'),
                    compact: true,
                    caption: tr.homeHelper,
                    off: _noHelper(mode),
                    semanticLabel: tr.homeHelper,
                    // greyed out: the line under it says why
                    items: [
                      for (final h in Helper.values)
                        (
                          h,
                          helperName(h),
                          _noHelper(mode) ? helperOffNote(mode) : _helperSub(h),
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
      // liar has no limit on tries, as the mastermind
      case GameMode.mastermind:
      case GameMode.liar:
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
      case GameMode.blitz:
        return blitzSetup(
          lang: lang,
          length: length,
          onLength: (n) => appState.setup(length: n),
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
          extra: tr.homeExtraTries(lockdownTries),
          length: length,
          lengths: lang.lengths,
          available: lang.counts[length],
          onChanged: (h, n) => appState.setup(hearts: h, length: n),
        );
      default:
        final themed = mode == GameMode.themed;
        final dark = mode == GameMode.afterDark;
        return DifficultyMatrix(
          compact: true,
          cellHeight: mode.multi ? 22 : null,
          tries: appState.tries,
          // a quartet and a relay race add tries, as the game does (triesFor)
          extra: mode == GameMode.duo
              ? tr.duoExtra
              : mode.multi
              ? tr.homeExtraTriesPlus(mode.extraTries)
              : '',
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
          available: themed
              ? Geography.counts[length]
              : dark
              ? afterDarkCounts[length] ?? 0
              : lang.counts[length],
          tooFew: dark ? afterDarkTooFew : null,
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
      title: tr.helpHeadDaily,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(pageMargin, 0, pageMargin, 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 0, 2, 12),
            child: Text(
              tr.homeDailyNote,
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
