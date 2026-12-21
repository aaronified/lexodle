import 'package:flutter/material.dart';

import 'motion.dart';

import 'app_log.dart';
import 'first_run/mode_lesson_page.dart';
import 'ladder.dart';
import 'learn_log.dart';
import 'mode_filter.dart';
import 'mode_wheel.dart' show modeIconName;
import 'modes.dart';
import 'main.dart';
import 'routes.dart';
import 'store.dart' show AppState;
import 'language_picker.dart';
import 'ui.dart';
import 'ui_kit.dart';
import 'words.dart';

/// The start of learn mode: the things to do, in two labelled groups (start
/// here, and train), each with how it has been going in the language chosen
/// (at the one length learn works at, see [AppState.learnLength]), and the
/// days in a row something was learned. Free practice shows you the answer;
/// the two drills hide it. Before step 'learn' (game 24) it lists
/// how to play each open mode, and the drills still to come.
class LearnHomePage extends StatelessWidget {
  const LearnHomePage({super.key, required this.bank});
  final WordBank bank;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final c = Theme.of(context).colorScheme;
        final mode = appState.learnMode;
        final log = appState.learnLog;
        final today = DateTime.now().toIso8601String().substring(0, 10);
        final streak = log.streak(today);
        // before step 'learn' the page holds only how to play each open mode
        final full = appState.stepOpen('learn');
        // learn is four things for the modes with a board of one word to find:
        // the opening, how to play, how to master and a quiz
        final four = const {
          GameMode.classic,
          GameMode.blind,
          GameMode.mastermind,
        }.contains(mode);
        final modes = [
          for (final m in openModes(appState.level))
            if (GameMode.loopFor(appState.lang).contains(m)) m,
        ];
        return Scaffold(
          body: SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                // the language slider is the top bar; the mode slider comes
                // first under it, then the line with the length learnt at
                child: UnderTopBar(
                  bar: const TopBar(slider: LanguageBar(pill: true)),
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      topBarInset,
                      16,
                      24 + MediaQuery.paddingOf(context).bottom,
                    ),
                    children: [
                      // before step 'learn': how to play each open mode,
                      // then the drills still to come; no slider, no caption
                      if (!full) ...[
                        const SectionLabel('start here', first: true),
                        GroupedList(
                          rows: [
                            for (final m in modes)
                              howToPlayRow(
                                context,
                                m,
                                key: ValueKey(
                                  'learn-card-how-to-play-${m.name}',
                                ),
                              ),
                          ],
                        ),
                        const SectionLabel('train'),
                        GroupedList(
                          rows: [
                            _drillsAhead(context),
                            if (appState.stepOpen('solver'))
                              _solver(context, null),
                          ],
                        ),
                      ],
                      if (full) ...[
                        if (modes.length > 1)
                          ModeFilter(
                            key: const ValueKey('learn-modes'),
                            showAll: false,
                            selected: mode,
                            modes: modes,
                            onSelect: (m) {
                              if (m == null) return;
                              try {
                                appState.setLearnMode(m);
                              } catch (e) {
                                appLog.w(
                                  'learn',
                                  'could not switch mode: ${e.runtimeType}',
                                );
                              }
                            },
                          ),
                        if (modes.length > 1) const SizedBox(height: 12),
                        LearnCaptionSlot(
                          key: const ValueKey('learn-caption'),
                          modes: modes.isEmpty ? [mode] : modes,
                          selected: mode,
                        ),
                        const SectionLabel('start here', first: true),
                        GroupedList(
                          rows: [
                            howToPlayRow(
                              context,
                              mode,
                              key: const ValueKey('learn-card-how-to-play'),
                            ),
                          ],
                        ),
                        const SectionLabel('train'),
                        GroupedList(
                          rows: [
                            // the master page for the modes with a board
                            // of one word, else the strategy guide
                            if (four)
                              _lesson(
                                context,
                                title: 'how to master ${mode.label}',
                                about:
                                    'play a word with every number to hand: '
                                    'the words that fit, the best guesses and '
                                    'the logic of each colour',
                                route: Routes.learnMaster,
                                key: 'learn-card-master',
                                icon: 'school',
                              )
                            else
                              _lesson(
                                context,
                                title: 'how to master ${mode.label}',
                                about:
                                    'strategy for the mode you have selected',
                                route: Routes.learnGuide,
                                key: 'learn-card-guide',
                                icon: 'school',
                              ),
                            _lesson(
                              context,
                              title: 'the opening',
                              about: four
                                  ? 'the best first guess, then the best '
                                        'second and third for any colours it '
                                        'can show'
                                  : 'the best first guess, then the best '
                                        'second guess for each colour it can '
                                        'show',
                              route: Routes.learnOpening,
                              key: 'learn-card-opening',
                              icon: 'bolt',
                            ),
                            if (four)
                              _lesson(
                                context,
                                title: 'guess the best',
                                about:
                                    'four guesses: which splits the rest best, '
                                    'or got the luckiest reply',
                                route: Routes.learnGuess,
                                key: 'learn-card-guess',
                                icon: 'bulb',
                              ),
                            if (!four) ...[
                              _lesson(
                                context,
                                title: 'the styles',
                                about:
                                    'the three habits of the opening and the '
                                    'two of the end, and luck, explained',
                                route: Routes.learnStyles,
                                key: 'learn-card-styles',
                                icon: 'sparkles',
                              ),
                              _card(
                                context,
                                LearnKind.clue,
                                'read the clue',
                                'a guess and its clues, four ${thingOf(mode)}: which one fits',
                                Routes.learnClue,
                                log,
                                'zoom-question',
                              ),
                              _card(
                                context,
                                LearnKind.free,
                                'practise ${mode == GameMode.equations ? 'an equation' : 'a ${thingOf(mode, plural: false)}'}',
                                mode == GameMode.mastermind
                                    ? 'the opponent answers as in the game. '
                                          'find the best split at each step'
                                    : 'the answer is shown. find the best '
                                          'guess at each step',
                                Routes.learnFree,
                                log,
                                'dice-5',
                              ),
                              _card(
                                context,
                                LearnKind.choose,
                                'choose the best',
                                'ten positions, four ${thingOf(mode)} each: which splits the rest best',
                                Routes.learnChoose,
                                log,
                                'scale',
                              ),
                              _card(
                                context,
                                LearnKind.closing,
                                'closing',
                                mode == GameMode.mastermind
                                    ? 'ten endgames: few words left. which '
                                          'guess splits them best'
                                    : 'ten endgames: few ${thingOf(mode)} left, '
                                          'few tries. which guess wins in time',
                                Routes.learnClosing,
                                log,
                                'shield-check',
                              ),
                              _card(
                                context,
                                LearnKind.sequence,
                                'three ${thingOf(mode)}',
                                'find three ${thingOf(mode)} to play first that '
                                    'tell the answers apart best',
                                Routes.learnSequence,
                                log,
                                'square-number-3',
                              ),
                            ],
                            if (appState.stepOpen('solver'))
                              _solver(context, mode),
                          ],
                        ),
                      ],
                      if (full && streak > 0) ...[
                        const SizedBox(height: 12),
                        TonalCard(
                          child: Text(
                            '$streak ${streak == 1 ? 'day' : 'days'} in a row',
                            key: const ValueKey('learn-streak'),
                            style: TextStyle(
                              color: c.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// The drills before step 'learn': a dim row, no tap, with the games still
  /// to go.
  GroupRow _drillsAhead(BuildContext context) {
    final at = gamesOf('learn');
    final left = (at - appState.level).clamp(1, at);
    Widget dim(Widget w) => Opacity(opacity: .55, child: w);
    return GroupRow(
      key: const ValueKey('learn-drills-ahead'),
      leading: dim(const TonalTile('school')),
      title: dim(const Text('drills for every mode')),
      subtitle: dim(
        Text('opens at game $at · $left ${left == 1 ? 'game' : 'games'} to go'),
      ),
      chevron: false,
    );
  }

  /// The solver, last in train. It has no answer for blind, the equations
  /// and geography ([solverIn]): there it is dimmed with no tap, as the drills
  /// still to come are, and says why. Before step 'learn' ([mode] null) no
  /// mode is in view, so it is always there.
  GroupRow _solver(BuildContext context, GameMode? mode) {
    if (mode != null && !solverIn(mode)) {
      Widget dim(Widget w) => Opacity(opacity: .55, child: w);
      return GroupRow(
        key: const ValueKey('learn-card-solver'),
        leading: dim(const TonalTile('calculator')),
        title: dim(const Text('solver')),
        subtitle: dim(Text('not for ${mode.label}')),
        chevron: false,
      );
    }
    return GroupRow(
      key: const ValueKey('learn-card-solver'),
      leading: const TonalTile('calculator'),
      title: const Text('solver'),
      subtitle: const Text('enter your colours, see the words left'),
      onTap: () {
        try {
          // on the mode learn shows; with none, on the free play mode
          Navigator.pushNamed(context, Routes.solver, arguments: mode);
        } catch (e) {
          appLog.w('learn', 'could not open the solver: ${e.runtimeType}');
        }
      },
    );
  }

  /// A lesson: something to read, so there is no progress to show.
  GroupRow _lesson(
    BuildContext context, {
    required String title,
    required String about,
    required String route,
    required String key,
    required String icon,
  }) {
    return GroupRow(
      key: ValueKey(key),
      leading: TonalTile(icon),
      title: Text(title),
      subtitle: Text(about),
      onTap: () => Navigator.pushNamed(context, route),
    );
  }

  /// One activity: its name, what it is, and how it has been going (or 'new')
  /// at the trailing edge, with a tap to start.
  GroupRow _card(
    BuildContext context,
    LearnKind kind,
    String title,
    String about,
    String route,
    LearnLog log,
    String icon,
  ) {
    final c = Theme.of(context).colorScheme;
    final mine = log.where(
      kind: kind,
      language: bank.language.code,
      length: appState.learnLength,
      mode: appState.learnMode,
    );
    final trend = log.recentSkill(
      12,
      kind: kind,
      language: bank.language.code,
      length: appState.learnLength,
      mode: appState.learnMode,
    );
    final String progress;
    if (mine.isEmpty) {
      progress = 'new';
    } else {
      final last = mine.last;
      final what = switch (kind) {
        LearnKind.free =>
          'last ${thingOf(appState.learnMode, plural: false)}: ${last.right} of ${last.questions} guesses the best',
        LearnKind.sequence => 'last set',
        _ => 'last round: ${last.right} of ${last.questions} right',
      };
      progress = '$what · skill ${last.avgSkill.round()}';
    }
    return GroupRow(
      key: ValueKey('learn-card-${kind.name}'),
      leading: TonalTile(icon),
      title: Text(title),
      subtitle: Text(about),
      trailing: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 120),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (trend.isNotEmpty)
              Text(
                sparkline(trend),
                key: ValueKey('learn-trend-${kind.name}'),
                style: TextStyle(color: c.primary, letterSpacing: 1),
              ),
            Text(
              progress,
              key: ValueKey('learn-progress-${kind.name}'),
              textAlign: TextAlign.end,
            ),
          ],
        ),
      ),
      onTap: () => Navigator.pushNamed(context, route),
    );
  }
}

/// Whether the learn tab offers the solver for [mode]: not for blind, the
/// equations or geography, as the game modes popup did before it moved here.
bool solverIn(GameMode mode) =>
    mode != GameMode.blind &&
    mode != GameMode.equations &&
    mode != GameMode.themed;

/// The row that opens the lesson of [mode]: its rules and its screen, as a
/// short game. In learn, and at the end of you before the learn tab shows.
GroupRow howToPlayRow(BuildContext context, GameMode mode, {Key? key}) {
  return GroupRow(
    key: key,
    leading: TonalTile(modeIconName(mode)),
    title: Text('how to play ${mode.label}'),
    subtitle: const Text('the rules and the screen, as a short game'),
    onTap: () {
      try {
        Navigator.of(context).push(
          AppPageRoute<void>(
            builder: (ctx) => ModeLessonPage(
              mode: mode,
              onDone: () {
                try {
                  Navigator.of(ctx).pop();
                } catch (e) {
                  appLog.w(
                    'learn',
                    'could not leave the lesson: ${e.runtimeType}',
                  );
                }
              },
            ),
          ),
        );
      } catch (e) {
        appLog.w('learn', 'could not open the lesson: ${e.runtimeType}');
      }
    },
  );
}

/// The line under the learn tab's mode slider: what learn trains, and the one
/// length it works at (5 letters, or 8 tiles for the equations, #261). It
/// keeps the room of its tallest version among [modes], so the slider and the
/// rows under it stay put when the mode changes.
class LearnCaptionSlot extends StatelessWidget {
  const LearnCaptionSlot({
    super.key,
    required this.modes,
    required this.selected,
  });

  /// The modes the slider offers: each one's line is laid out, not shown.
  final List<GameMode> modes;
  final GameMode selected;

  /// The line for [m].
  static String textOf(GameMode m) {
    final n = AppState.learnLengthOf(m);
    final unit = m == GameMode.equations ? 'tiles' : 'letters';
    return 'get better at the first guesses, and at seeing '
        'which ${thingOf(m, plural: false)} splits the rest best'
        ' · $n $unit';
  }

  @override
  Widget build(BuildContext context) {
    final all = [...modes, if (!modes.contains(selected)) selected];
    // the caption's own style, on the text style around it, as Text lays it
    final base = DefaultTextStyle.of(context);
    final style = base.style.merge(
      const TextStyle(fontSize: captionSize, letterSpacing: 2),
    );
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        // the room of the tallest line, laid out at this width and not shown
        var tallest = 0.0;
        for (final m in all) {
          final p = TextPainter(
            text: TextSpan(text: textOf(m), style: style),
            textDirection: direction,
            textScaler: scaler,
            textHeightBehavior: base.textHeightBehavior,
          )..layout(maxWidth: box.maxWidth);
          if (p.height > tallest) tallest = p.height;
          p.dispose();
        }
        return ConstrainedBox(
          constraints: BoxConstraints(minHeight: tallest),
          child: Align(
            alignment: Alignment.topLeft,
            heightFactor: 1,
            child: Caption(textOf(selected)),
          ),
        );
      },
    );
  }
}
