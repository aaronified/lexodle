import 'dart:math';

import 'package:flutter/material.dart';

import 'app_log.dart';
import 'first_run/mode_lesson_page.dart';
import 'l10n/tr.dart';
import 'ladder.dart';
import 'language_picker.dart';
import 'main.dart';
import 'mode_wheel.dart' show modeIconName;
import 'motion.dart';
import 'modes.dart';
import 'routes.dart';
import 'tonal.dart';
import 'ui.dart';
import 'ui_kit.dart';
import 'words.dart';

/// What the learn tab has, as the tab and the about page name it (both build
/// from [learnItemsOf], so neither lists what the other does not have).
enum LearnItem {
  howToPlay,
  master,
  opening,
  guessBest,
  counts,
  comparing,
  pencil,
  spot,
  maths,
  solver;

  /// Its name in the learn tab, for [mode].
  String title(GameMode mode) => switch (this) {
    howToPlay => tr.learnHowToPlay(mode.label),
    master => tr.learnHowToMaster(mode.label),
    opening => tr.learnOpeningTitle,
    guessBest => tr.learnGuessBest,
    counts => tr.learnGuideCounts,
    comparing => tr.learnGuideComparing,
    pencil => tr.learnGuidePencil,
    spot => tr.learnSpotTitle,
    maths => tr.learnMathsTitle,
    solver => tr.learnSolver,
  };

  /// What it is, the line under its name.
  String about(GameMode mode) => switch (this) {
    howToPlay => tr.learnHowToPlaySub,
    master => mode == GameMode.liar ? tr.learnGuideAbout : tr.learnMasterAbout,
    opening => tr.learnOpeningAboutFour,
    guessBest => tr.learnGuessBestAbout,
    counts => tr.learnGuideBothCounts,
    comparing => tr.learnGuideChangeOne,
    pencil => tr.learnGuidePencilWorked,
    spot => tr.learnSpotAbout,
    maths => tr.helpMathsLine,
    solver => tr.learnSolverAbout,
  };

  /// Its icon in the learn tab, a Tabler name.
  String icon(GameMode mode) => switch (this) {
    howToPlay => modeIconName(mode),
    master => 'school',
    opening => 'bolt',
    guessBest => 'bulb',
    counts => 'square-number-3',
    comparing => 'scale',
    pencil => 'feather',
    spot => 'zoom-question',
    maths => 'microscope',
    solver => 'calculator',
  };
}

/// The modes learn has material for, one pill each.
const learnPills = [GameMode.classic, GameMode.blind, GameMode.liar];

/// The lessons and drills of [mode] under its pill; none for the other modes,
/// which have only how to play.
List<LearnItem> learnMaterialOf(GameMode mode) => switch (mode) {
  GameMode.classic => const [
    LearnItem.master,
    LearnItem.opening,
    LearnItem.guessBest,
  ],
  GameMode.blind => const [
    LearnItem.master,
    LearnItem.counts,
    LearnItem.comparing,
    LearnItem.pencil,
  ],
  GameMode.liar => const [LearnItem.master, LearnItem.spot],
  _ => const [],
};

/// Everything the learn tab has for [mode], in its order.
List<LearnItem> learnItemsOf(GameMode mode) => [
  LearnItem.howToPlay,
  LearnItem.maths,
  ...learnMaterialOf(mode),
  LearnItem.solver,
];

/// The learn tab. From step 'learn' (game 24): how to play any mode (a mode
/// swiper and its button), the maths behind the numbers, the material of
/// classic, blind or liar, and the solver. Before it: how to play each open
/// mode, and the drills still to come.
class LearnHomePage extends StatefulWidget {
  const LearnHomePage({super.key, required this.bank});
  final WordBank bank;

  @override
  State<LearnHomePage> createState() => _LearnHomePageState();
}

class _LearnHomePageState extends State<LearnHomePage> {
  GameMode _pill = GameMode.classic;

  List<GameMode> get _modes {
    final loop = GameMode.loopFor(appState.lang);
    final open = [
      for (final m in openModes(appState.level))
        if (loop.contains(m)) m,
    ];
    return open.isEmpty ? [GameMode.classic] : open;
  }

  /// Opens [route] with learn on [mode], as the lessons read it.
  void _open(String route, GameMode mode, {Object? arguments}) {
    try {
      appState.setLearnMode(mode);
      Navigator.pushNamed(context, route, arguments: arguments);
    } catch (e) {
      appLog.w('learn', 'could not open a lesson: ${e.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        // before step 'learn' the page holds only how to play each open mode
        final full = appState.stepOpen('learn');
        final modes = _modes;
        return Scaffold(
          body: SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: UnderTopBar(
                  bar: const TopBar(slider: LanguageBar(pill: true)),
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(
                      pageMargin,
                      topBarInset,
                      pageMargin,
                      tabEndGap + MediaQuery.paddingOf(context).bottom,
                    ),
                    children: full
                        ? _full(context, modes)
                        : _early(context, modes),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// The page before step 'learn': how to play each open mode, then the drills
  /// still to come.
  List<Widget> _early(BuildContext context, List<GameMode> modes) => [
    SectionLabel(tr.learnStartHere, top: 0),
    GroupedList(
      rows: [
        for (final m in modes)
          howToPlayRow(
            context,
            m,
            key: ValueKey('learn-card-how-to-play-${m.name}'),
          ),
      ],
    ),
    SectionLabel(tr.learnTrain),
    GroupedList(
      rows: [
        _drillsAhead(context),
        if (appState.stepOpen('solver')) _solver(context, null),
      ],
    ),
  ];

  List<Widget> _full(BuildContext context, List<GameMode> modes) {
    final bar = appState.learnBarMode;
    final shown = modes.contains(bar) ? bar : modes.first;
    return [
      _howToPlayBar(context, modes, shown),
      const SizedBox(height: 16),
      GroupedList(
        rows: [
          _row(
            LearnItem.maths,
            _pill,
            'learn-card-maths',
            () => _open(Routes.learnMaths, GameMode.classic),
          ),
        ],
      ),
      const SizedBox(height: 24),
      Wrap(
        key: const ValueKey('learn-pills'),
        spacing: 6,
        children: [
          for (final m in learnPills)
            if (modes.contains(m)) _pillChip(context, m),
        ],
      ),
      const SizedBox(height: 4),
      GroupedList(rows: _material(_pill)),
      const SizedBox(height: 28),
      if (appState.stepOpen('solver'))
        GroupedList(rows: [_solver(context, GameMode.classic)]),
    ];
  }

  /// The Today tab's free play bar, for how to play: a mode swiper with arrows
  /// and dots, and a button that opens the lesson of the mode it shows.
  Widget _howToPlayBar(
    BuildContext context,
    List<GameMode> modes,
    GameMode shown,
  ) {
    final slider = ChoiceSlider<GameMode>(
      id: 'learn-bar',
      title: tr.helpHowToPlay,
      caption: tr.helpHowToPlay,
      float: false,
      compact: true,
      items: [
        for (final m in modes)
          ChoiceItem<GameMode>(value: m, label: m.label, icon: modeIconName(m)),
      ],
      selected: shown,
      onChanged: (m) {
        try {
          appState.setLearnBarMode(m);
        } catch (e) {
          appLog.w('learn', 'could not switch mode: ${e.runtimeType}');
        }
      },
    );
    final button = SizedBox(
      height: 48,
      child: FilledButton(
        key: const ValueKey('learn-play'),
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          minimumSize: const Size(80, 48),
        ),
        onPressed: () => openLesson(context, shown),
        child: Text(tr.homeSectionLearn),
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        // a narrow phone with large text or a long word for "learn" leaves no
        // room for the mode's name beside the button: it goes below
        final label = TextPainter(
          text: TextSpan(
            text: tr.homeSectionLearn,
            style: Theme.of(context).textTheme.labelLarge,
          ),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();
        final wide = max(80.0, label.width + 28);
        label.dispose();
        // the button, the gap, the bar's padding and its arrows
        final room = box.maxWidth - wide - 8 - 8 - (modes.length > 1 ? 96 : 0);
        final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
        if (room < 30 + 70 * scale) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [slider, const SizedBox(height: 8), button],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: slider),
            const SizedBox(width: 8),
            button,
          ],
        );
      },
    );
  }

  /// One of the pills that switch the material below them.
  Widget _pillChip(BuildContext context, GameMode m) {
    final c = Theme.of(context).colorScheme;
    final on = m == _pill;
    final ink = on ? c.onSecondaryContainer : c.onSurface;
    return Semantics(
      button: true,
      selected: on,
      child: InkWell(
        key: ValueKey('learn-pill-${m.name}'),
        borderRadius: BorderRadius.circular(24),
        onTap: () => setState(() => _pill = m),
        // 48 to touch, 36 to see
        child: SizedBox(
          height: 48,
          child: Center(
            widthFactor: 1,
            child: Container(
              constraints: const BoxConstraints(minHeight: 36),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: on ? c.secondaryContainer : tonesOf(context).s1,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TablerIcon(modeIconName(m), size: 14, color: ink),
                  const SizedBox(width: 6),
                  Text(
                    m.label,
                    style: TextStyle(
                      fontSize: captionSize,
                      color: ink,
                      fontWeight: on ? FontWeight.bold : null,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<GroupRow> _material(GameMode m) => [
    for (final (i, item) in learnMaterialOf(m).indexed)
      _row(
        item,
        m,
        'learn-card-${item.name}',
        () => switch (item) {
          // liar's master is its strategy guide
          LearnItem.master => _open(
            m == GameMode.liar ? Routes.learnGuide : Routes.learnMaster,
            m,
          ),
          LearnItem.opening => _open(Routes.learnOpening, m),
          LearnItem.guessBest => _open(Routes.learnGuess, m),
          LearnItem.spot => _open(Routes.learnSpot, m),
          // blind's sections, each a page of its own (after master)
          _ => _open(Routes.learnGuide, m, arguments: i - 1),
        },
      ),
  ];

  GroupRow _row(LearnItem item, GameMode mode, String key, VoidCallback tap) =>
      GroupRow(
        key: ValueKey(key),
        leading: TonalTile(item.icon(mode)),
        title: Text(item.title(mode)),
        subtitle: Text(item.about(mode)),
        // the drill is new: it says so until it is first opened
        trailing: item == LearnItem.spot && !appState.spotSeen
            ? Text(tr.learnNew, key: const ValueKey('learn-spot-new'))
            : null,
        onTap: tap,
      );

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

  /// The solver, last on the page. From the full page it opens on classic; before
  /// step 'learn' ([mode] null) on free play's mode.
  GroupRow _solver(BuildContext context, GameMode? mode) {
    return GroupRow(
      key: const ValueKey('learn-card-solver'),
      leading: const TonalTile('calculator'),
      title: Text(tr.learnSolver),
      subtitle: Text(tr.learnSolverAbout),
      onTap: () {
        try {
          Navigator.pushNamed(context, Routes.solver, arguments: mode);
        } catch (e) {
          appLog.w('learn', 'could not open the solver: ${e.runtimeType}');
        }
      },
    );
  }
}

/// Opens the lesson of [mode]: its rules and its screen, as a short game.
void openLesson(BuildContext context, GameMode mode) {
  try {
    Navigator.of(context).push(
      AppPageRoute<void>(
        builder: (ctx) => ModeLessonPage(
          mode: mode,
          onDone: () {
            try {
              Navigator.of(ctx).pop();
            } catch (e) {
              appLog.w('learn', 'could not leave the lesson: ${e.runtimeType}');
            }
          },
        ),
      ),
    );
  } catch (e) {
    appLog.w('learn', 'could not open the lesson: ${e.runtimeType}');
  }
}

/// The row that opens the lesson of [mode]. In learn before step 'learn', and
/// at the end of you before the learn tab shows.
GroupRow howToPlayRow(BuildContext context, GameMode mode, {Key? key}) {
  return GroupRow(
    key: key,
    leading: TonalTile(modeIconName(mode)),
    title: Text(tr.learnHowToPlay(mode.label)),
    subtitle: Text(tr.learnHowToPlaySub),
    onTap: () => openLesson(context, mode),
  );
}
