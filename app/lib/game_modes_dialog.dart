import 'package:flutter/material.dart';

import 'blitz_page.dart' show blitzSetup;
import 'difficulty.dart';
import 'equations.dart';
import 'geography.dart';
import 'main.dart';
import 'mode_settings_page.dart' show helperName, shareSlider, showDailyInfo;
import 'packs.dart';
import 'page_sheet.dart';
import 'app_log.dart';
import 'modes.dart';
import 'routes.dart';
import 'stepper_choice.dart';
import 'store.dart' show Helper;
import 'ui.dart';
import 'words.dart';
import 'l10n/tr.dart';

/// The game modes popup, a sheet like settings: mode, how often the words share
/// letters, difficulty (tries and word length), how the word is drawn, the
/// helper level, and play, all on one screen with no scroll (#379).
/// The solver and learn are in the learn tab. Changes apply and are saved as
/// they are made. It is a route of its own ([Routes.gameModes]).
class GameModesDialog extends StatefulWidget {
  const GameModesDialog({super.key});

  @override
  State<GameModesDialog> createState() => _GameModesDialogState();
}

class _GameModesDialogState extends State<GameModesDialog> {
  // the list is cached once read, so it is usually there at once
  List<Language>? _langs = WordBank.loadedLanguages;

  /// The theme being looked at, and the mythology. Only geography can be played.
  String _theme = 'geography';
  String _myth = 'greek';

  @override
  void initState() {
    super.initState();
    void failed(Object e) =>
        appLog.w('modes', 'could not load the lists ${e.runtimeType}');
    try {
      if (_langs == null) {
        WordBank.languages().then((l) {
          if (mounted) setState(() => _langs = l);
        }, onError: failed);
      }
      // the equations are counted once read, like the places
      if (Equations.counts.isEmpty) {
        WordBank.languages()
            .then(
              (l) => Equations.load(
                l.firstWhere(
                  (x) => x.code == appState.lang,
                  orElse: () => l.first,
                ),
              ),
            )
            .then((_) {
              if (mounted) setState(() {});
            }, onError: failed);
      }
      // the places are counted once read, for the difficulty's summary
      if (Geography.counts.isEmpty) {
        WordBank.languages()
            .then((l) => Geography.load(l.firstWhere((x) => x.code == 'en')))
            .then((_) {
              if (mounted) setState(() {});
            }, onError: failed);
      }
    } catch (e) {
      failed(e);
    }
  }

  /// The modes' descriptions on one line each, so the mode box fits one
  /// line at 360 dp; the tries the multi modes add are in them.
  static String _sub(GameMode m) => switch (m) {
    GameMode.quartet => tr.homeShortQuartet(m.extraTries),
    GameMode.relay => tr.homeShortRelay(m.extraTries),
    GameMode.lockdown => tr.homeShortLockdown,
    GameMode.mastermind => tr.homeShortMastermind,
    GameMode.duo => tr.duoShort(m.extraTries),
    _ => m.sub,
  };

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final langs = _langs;
    // a sheet like settings and mode settings, attached to the bottom; what
    // the daily always uses is behind the info button, as on mode settings
    return PageSheet(
      title: tr.homeGameModes,
      trailing: [
        IconButton(
          key: const ValueKey('modes-daily-info'),
          tooltip: tr.homeDailyUses,
          icon: TablerIcon('info-circle', size: 24, color: c.onSurface),
          onPressed: () => showDailyInfo(context),
        ),
      ],
      child: ListenableBuilder(
        listenable: appState,
        builder: (context, _) {
          final mode = appState.mode;
          final lang = langs?.firstWhere(
            (l) => l.code == appState.lang,
            orElse: () => langs.first,
          );
          final length = lang == null
              ? appState.length
              : lang.lengths.contains(appState.length)
              ? appState.length
              : lang.lengths.first;
          const gap = SizedBox(height: 6);
          return ListView(
            key: const ValueKey('game-modes-list'),
            padding: const EdgeInsets.fromLTRB(pageMargin, 0, pageMargin, 0),
            children: [
              // one full-width box: the name, a line of what it is, the dots
              StepperChoice<GameMode>(
                key: const ValueKey('mode-stepper'),
                inside: true,
                semanticLabel: tr.homeMode,
                items: [
                  for (final m in playableModes(appState.lang))
                    (m, m.label, _sub(m)),
                ],
                selected: mode,
                onChanged: (m) => appState.setup(mode: m),
              ),
              if (mode == GameMode.themed && _showThemes) ..._themedChoices(c),
              // only the modes with several words have words that can share
              // letters
              if (mode.multi) ...[
                gap,
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: shareSlider(hints: true),
                ),
              ],
              if (mode == GameMode.mastermind) ...[
                gap,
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
              ],
              if (lang != null) ...[gap, _difficulty(mode, lang, length)],
              // the two have no word to draw and no helper
              if (!mode.endless && !mode.isEquations) ...[
                gap,
                Row(
                  children: [
                    Expanded(child: _draw(mode)),
                    const SizedBox(width: 8),
                    Expanded(child: _helper(mode)),
                  ],
                ),
              ],
              gap,
              // replaces the popup, so back from it is home; diy has its own
              // row in you > play
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const ValueKey('settings-play'),
                  onPressed:
                      mode == GameMode.themed && _theme != 'geography' ||
                          mode == GameMode.afterDark &&
                              afterDarkTooFew(length) != null
                      ? null
                      : () => _go(context, Routes.play),
                  child: Text(tr.homePlay),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Replaces the popup with [route], so back from it is home.
  void _go(BuildContext context, String route) {
    try {
      Navigator.pushReplacementNamed(context, route);
    } catch (e) {
      appLog.w('modes', 'could not open a page ${e.runtimeType}');
    }
  }

  /// How the answer is drawn, as a small box: the sigmoid curve, every word
  /// equally, or by how common each word is; in geography the places' two.
  Widget _draw(GameMode mode) => StepperChoice<Draw>(
    key: ValueKey(
      mode == GameMode.themed ? 'draw-stepper-themed' : 'draw-stepper',
    ),
    inside: true,
    narrow: true,
    caption: tr.homeWordDraw,
    semanticLabel: tr.homeWordDraw,
    items: mode == GameMode.themed
        ? [
            (Draw.sigmoid, tr.homeDrawWellKnown, null),
            (Draw.equal, tr.homeDrawAllPlaces, null),
          ]
        : [for (final d in Draw.values) (d, d.label, null)],
    selected: mode == GameMode.themed && appState.draw == Draw.frequency
        ? Draw.sigmoid
        : appState.draw,
    onChanged: (d) => appState.setup(draw: d),
  );

  /// The helper as a small box, or the colour logic in blind. The helper
  /// shows in classic and lockdown only, so for the other modes it is greyed:
  /// dimmed, and out of reach of touch and keys.
  Widget _helper(GameMode mode) {
    if (mode == GameMode.blind) {
      return StepperChoice<bool>(
        key: const ValueKey('assist-choice'),
        inside: true,
        narrow: true,
        caption: tr.homeColourLogic,
        semanticLabel: tr.homeColourLogic,
        items: [(true, tr.settingsOn, null), (false, tr.settingsOff, null)],
        selected: appState.blindAssist,
        onChanged: (on) => appState.setup(blindAssist: on),
      );
    }
    final off = _noHelper(mode);
    return KeyedSubtree(
      key: const ValueKey('helper-fade'),
      child: AbsorbPointer(
        absorbing: off,
        child: ExcludeFocus(
          excluding: off,
          child: StepperChoice<Helper>(
            key: const ValueKey('helper-stepper'),
            inside: true,
            narrow: true,
            caption: tr.homeHelper,
            off: off,
            semanticLabel: off ? tr.homeHelperSpoken : tr.homeHelper,
            items: [for (final h in Helper.values) (h, helperName(h), null)],
            selected: appState.helper,
            onChanged: (h) => appState.setup(helper: h),
          ),
        ),
      ),
    );
  }

  /// The matrix's cells, shorter than on mode settings (26) so the sheet
  /// fits 360x640 in quartet and relay race.
  static const _cell = 22.0;

  /// The compact difficulty matrix of the mode settings page, its cells 22.
  Widget _difficulty(GameMode mode, Language lang, int length) {
    switch (mode) {
      case GameMode.equations:
        return DifficultyMatrix(
          compact: true,
          cellHeight: _cell,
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
          cellHeight: _cell,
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
          cellHeight: _cell,
          key: const ValueKey('blind-matrix'),
          tries: appState.blindTries,
          levels: blindTriesLevels,
          length: length,
          lengths: lang.lengths,
          available: lang.counts[length],
          onChanged: (t, n) => appState.setup(blindTries: t, length: n),
        );
      case GameMode.lockdown:
        // lockdown is judged by its hearts, with its tries fixed
        return DifficultyMatrix(
          compact: true,
          cellHeight: _cell,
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
          cellHeight: _cell,
          tries: appState.tries,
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

  /// Whether the theme choice is shown. Only geography can be played, so for now
  /// the themes (and the ones to come) are hidden; the code stays.
  static const _showThemes = false;

  static bool _noHelper(GameMode m) =>
      m.multi || m.added || m == GameMode.blind || m == GameMode.themed;

  /// The theme (and, for mythology, which one): swipers like the mode's. The
  /// themes still to come can be looked at, and cannot be played yet.
  List<Widget> _themedChoices(ColorScheme c) {
    final note = TextStyle(
      fontSize: captionSize,
      color: c.onSurface.withValues(alpha: dimAlpha),
    );
    return [
      const SizedBox(height: 14),
      const Caption('theme'),
      const SizedBox(height: 10),
      StepperChoice<String>(
        key: const ValueKey('theme-stepper'),
        semanticLabel: 'theme',
        items: [
          (
            'geography',
            'geography',
            'place names across the world, in english',
          ),
          for (final t in const ['mathematics', 'history', 'mythology'])
            (t, t, 'upcoming feature'),
        ],
        selected: _theme,
        onChanged: (t) => setState(() => _theme = t),
      ),
      const SizedBox(height: 8),
      Text(
        _theme == 'geography'
            ? 'countries, cities, rivers, mountains, lakes, bays. every guess has '
                  'an info dot that tells about the word.'
            : 'upcoming feature: this theme cannot be played yet.',
        key: const ValueKey('theme-note'),
        style: note,
      ),
      if (_theme == 'mythology') ...[
        const SizedBox(height: 14),
        const Caption('mythology'),
        const SizedBox(height: 10),
        StepperChoice<String>(
          key: const ValueKey('mythology-stepper'),
          semanticLabel: 'mythology',
          items: [
            for (final t in const [
              'greek',
              'egyptian',
              'chinese',
              'japanese',
              'indian',
            ])
              (t, t, 'upcoming feature'),
          ],
          selected: _myth,
          onChanged: (t) => setState(() => _myth = t),
        ),
      ],
    ];
  }
}
