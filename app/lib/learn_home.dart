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
import 'l10n/tr.dart';
import 'learn_text.dart' show thingKey;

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
                        SectionLabel(tr.learnStartHere, first: true),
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
                        SectionLabel(tr.learnTrain),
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
                        SectionLabel(tr.learnStartHere, first: true),
                        GroupedList(
                          rows: [
                            howToPlayRow(
                              context,
                              mode,
                              key: const ValueKey('learn-card-how-to-play'),
                            ),
                          ],
                        ),
                        SectionLabel(tr.learnTrain),
                        GroupedList(
                          rows: [
                            // the master page for the modes with a board
                            // of one word, else the strategy guide
                            if (four)
                              _lesson(
                                context,
                                title: tr.learnHowToMaster(mode.label),
                                about: tr.learnMasterAbout,
                                route: Routes.learnMaster,
                                key: 'learn-card-master',
                                icon: 'school',
                              )
                            else
                              _lesson(
                                context,
                                title: tr.learnHowToMaster(mode.label),
                                about: tr.learnGuideAbout,
                                route: Routes.learnGuide,
                                key: 'learn-card-guide',
                                icon: 'school',
                              ),
                            _lesson(
                              context,
                              title: tr.learnOpeningTitle,
                              about: four
                                  ? tr.learnOpeningAboutFour
                                  : tr.learnOpeningAbout,
                              route: Routes.learnOpening,
                              key: 'learn-card-opening',
                              icon: 'bolt',
                            ),
                            if (four)
                              _lesson(
                                context,
                                title: tr.learnGuessBest,
                                about: tr.learnGuessBestAbout,
                                route: Routes.learnGuess,
                                key: 'learn-card-guess',
                                icon: 'bulb',
                              ),
                            if (!four) ...[
                              _lesson(
                                context,
                                title: tr.learnStylesTitle,
                                about: tr.learnStylesAbout,
                                route: Routes.learnStyles,
                                key: 'learn-card-styles',
                                icon: 'sparkles',
                              ),
                              _card(
                                context,
                                LearnKind.clue,
                                tr.learnClueTitle,
                                tr.learnClueAbout(thingKey(mode)),
                                Routes.learnClue,
                                log,
                                'zoom-question',
                              ),
                              _card(
                                context,
                                LearnKind.free,
                                tr.learnPractise(thingKey(mode)),
                                mode == GameMode.mastermind
                                    ? tr.learnPractiseMastermind
                                    : tr.learnPractiseAbout,
                                Routes.learnFree,
                                log,
                                'dice-5',
                              ),
                              _card(
                                context,
                                LearnKind.choose,
                                tr.learnChooseTitle,
                                tr.learnChooseAbout(thingKey(mode)),
                                Routes.learnChoose,
                                log,
                                'scale',
                              ),
                              _card(
                                context,
                                LearnKind.closing,
                                tr.learnClosingTitle,
                                mode == GameMode.mastermind
                                    ? tr.learnClosingMastermind
                                    : tr.learnClosingAbout(thingKey(mode)),
                                Routes.learnClosing,
                                log,
                                'shield-check',
                              ),
                              _card(
                                context,
                                LearnKind.sequence,
                                tr.learnThree(thingKey(mode)),
                                tr.learnThreeAbout(thingKey(mode)),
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
                            tr.learnDaysInRow(streak),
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
      title: dim(Text(tr.learnDrillsAhead)),
      subtitle: dim(Text(tr.learnDrillsOpenAt(at, left))),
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
        title: dim(Text(tr.learnSolver)),
        subtitle: dim(Text(tr.learnSolverNot(mode.label))),
        chevron: false,
      );
    }
    return GroupRow(
      key: const ValueKey('learn-card-solver'),
      leading: const TonalTile('calculator'),
      title: Text(tr.learnSolver),
      subtitle: Text(tr.learnSolverAbout),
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
      progress = tr.learnNew;
    } else {
      final last = mine.last;
      final what = switch (kind) {
        LearnKind.free => tr.learnLastFree(
          thingKey(appState.learnMode),
          last.right,
          last.questions,
        ),
        LearnKind.sequence => tr.learnLastSet,
        _ => tr.learnLastRound(last.right, last.questions),
      };
      progress = tr.learnProgress(what, last.avgSkill.round());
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
    title: Text(tr.learnHowToPlay(mode.label)),
    subtitle: Text(tr.learnHowToPlaySub),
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
    return m == GameMode.equations
        ? tr.learnCaptionTiles(n)
        : tr.learnCaptionLetters(thingKey(m), n);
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
