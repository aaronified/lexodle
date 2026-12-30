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

/// What the learn tab has for a mode, in the order it lists them. The tab and
/// the about page both build from [learnItemsOf], so neither lists what the
/// other does not have.
enum LearnItem {
  howToPlay,
  master,
  guide,
  opening,
  guessBest,
  styles,
  clue,
  practise,
  choose,
  closing,
  sequence,
  solver;

  /// Its name in the learn tab, for [mode].
  String title(GameMode mode) => switch (this) {
    howToPlay => tr.learnHowToPlay(mode.label),
    master || guide => tr.learnHowToMaster(mode.label),
    opening => tr.learnOpeningTitle,
    guessBest => tr.learnGuessBest,
    styles => tr.learnStylesTitle,
    clue => tr.learnClueTitle,
    practise => tr.learnPractise(thingKey(mode)),
    choose => tr.learnChooseTitle,
    closing => tr.learnClosingTitle,
    sequence => tr.learnThree(thingKey(mode)),
    solver => tr.learnSolver,
  };

  /// Its icon in the learn tab, a Tabler name.
  String icon(GameMode mode) => switch (this) {
    howToPlay => modeIconName(mode),
    master || guide => 'school',
    opening => 'bolt',
    guessBest => 'bulb',
    styles => 'sparkles',
    clue => 'zoom-question',
    practise => 'dice-5',
    choose => 'scale',
    closing => 'shield-check',
    sequence => 'square-number-3',
    solver => 'calculator',
  };
}

/// The modes with a board of one word to find that learn teaches as four
/// things: the opening, how to play, how to master and a quiz.
bool _four(GameMode mode) => const {
  GameMode.classic,
  GameMode.blind,
  GameMode.mastermind,
}.contains(mode);

/// The lessons, drills and tools the learn tab has for [mode], in its order.
List<LearnItem> learnItemsOf(GameMode mode) => [
  LearnItem.howToPlay,
  // duo, liar and blitz have their lesson and their guide
  if (mode.added)
    LearnItem.guide
  else if (_four(mode)) ...[
    LearnItem.master,
    LearnItem.opening,
    LearnItem.guessBest,
  ] else ...[
    LearnItem.guide,
    LearnItem.opening,
    LearnItem.styles,
    LearnItem.clue,
    LearnItem.practise,
    LearnItem.choose,
    LearnItem.closing,
    LearnItem.sequence,
  ],
  if (solverIn(mode)) LearnItem.solver,
];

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
        final four = _four(mode);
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
                      pageMargin,
                      topBarInset,
                      pageMargin,
                      tabEndGap + MediaQuery.paddingOf(context).bottom,
                    ),
                    children: [
                      // before step 'learn': how to play each open mode,
                      // then the drills still to come; no slider, no caption
                      if (!full) ...[
                        // the first thing under the top bar, as on every tab
                        SectionLabel(tr.learnStartHere, top: 0),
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
                            for (final item in learnItemsOf(mode))
                              // how to play is above; the solver is below, as
                              // it is shown dimmed where it cannot help
                              if (item != LearnItem.howToPlay &&
                                  item != LearnItem.solver)
                                _row(context, item, mode, four, log),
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

  /// The row of a lesson or a drill of [mode] ([four]: see [_four]).
  GroupRow _row(
    BuildContext context,
    LearnItem item,
    GameMode mode,
    bool four,
    LearnLog log,
  ) {
    GroupRow lesson(String about, String route, String key) => _lesson(
      context,
      title: item.title(mode),
      about: about,
      route: route,
      key: key,
      icon: item.icon(mode),
    );
    GroupRow drill(LearnKind kind, String about, String route) => _card(
      context,
      kind,
      item.title(mode),
      about,
      route,
      log,
      item.icon(mode),
    );
    return switch (item) {
      // the master page for the modes with a board of one word, else the
      // strategy guide
      LearnItem.master => lesson(
        tr.learnMasterAbout,
        Routes.learnMaster,
        'learn-card-master',
      ),
      LearnItem.guide => lesson(
        tr.learnGuideAbout,
        Routes.learnGuide,
        'learn-card-guide',
      ),
      LearnItem.opening => lesson(
        four ? tr.learnOpeningAboutFour : tr.learnOpeningAbout,
        Routes.learnOpening,
        'learn-card-opening',
      ),
      LearnItem.guessBest => lesson(
        tr.learnGuessBestAbout,
        Routes.learnGuess,
        'learn-card-guess',
      ),
      LearnItem.styles => lesson(
        tr.learnStylesAbout,
        Routes.learnStyles,
        'learn-card-styles',
      ),
      LearnItem.clue => drill(
        LearnKind.clue,
        tr.learnClueAbout(thingKey(mode)),
        Routes.learnClue,
      ),
      LearnItem.practise => drill(
        LearnKind.free,
        mode == GameMode.mastermind
            ? tr.learnPractiseMastermind
            : tr.learnPractiseAbout,
        Routes.learnFree,
      ),
      LearnItem.choose => drill(
        LearnKind.choose,
        tr.learnChooseAbout(thingKey(mode)),
        Routes.learnChoose,
      ),
      LearnItem.closing => drill(
        LearnKind.closing,
        mode == GameMode.mastermind
            ? tr.learnClosingMastermind
            : tr.learnClosingAbout(thingKey(mode)),
        Routes.learnClosing,
      ),
      LearnItem.sequence => drill(
        LearnKind.sequence,
        tr.learnThreeAbout(thingKey(mode)),
        Routes.learnSequence,
      ),
      // (built by the page itself)
      LearnItem.howToPlay || LearnItem.solver => throw StateError(item.name),
    };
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
    !mode.added &&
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
