import 'package:flutter/material.dart';

import 'app_log.dart';
import 'changelog.dart';
import 'choose_dailies_sheet.dart';
import 'first_run/first_run_flow.dart';
import 'first_run/first_run_state.dart';
import 'main.dart' show appState;
import 'home.dart';
import 'ladder.dart' show learnTabOpen;
import 'learn_home.dart';
import 'routes.dart' show learnGate;
import 'update_check.dart' show appVersion;
import 'today_page.dart';
import 'words_page.dart';
import 'you_page.dart';
import 'ui_kit.dart';
import 'l10n/tr.dart';

/// The home route: the new four-tab shell unless the player turned the new look
/// off in the settings, which gives the old home page.
class HomeSwitch extends StatefulWidget {
  const HomeSwitch({super.key, this.screens = const FirstRunScreens()});

  /// The first run's screens (a test puts fakes here).
  final FirstRunScreens screens;

  @override
  State<HomeSwitch> createState() => _HomeSwitchState();
}

class _HomeSwitchState extends State<HomeSwitch> {
  // decided once: a player in the middle of the first run stays in it even
  // when the first game makes them a player with history
  late bool _firstRun = appState.newUi && firstRunDue();

  /// A new player has no past version to read about: mark this one seen.
  void _skipChangelog() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        if (appState.loaded &&
            appState.canRemember &&
            appState.changelogSeen != appVersion) {
          appState.noteChangelogSeen(appVersion);
        }
      } catch (e) {
        appLog.w('changelog', 'mark seen failed ${e.runtimeType}');
      }
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: appState,
    builder: (context, _) {
      if (_firstRun && appState.firstRunDone) _firstRun = false;
      if (!appState.newUi) return const HomePage();
      if (_firstRun) _skipChangelog();
      if (_firstRun) return FirstRunFlow(screens: widget.screens);
      return const AppShell();
    },
  );
}

/// Today, words, learn and you as four tabs; each page is a body and the pages
/// they open are pushed over the shell as before.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  static final _shells = <_AppShellState>[];

  /// Closes the pages over the shell and shows its tab [id], for a link that
  /// sends the player there. False, doing nothing, when no shell is on screen or
  /// it has no such tab.
  static bool showTab(BuildContext context, String id) {
    // the shell at the bottom of the pages: a link the app could not open
    // lays a second one on top of it, which the pop below takes away
    final shell = _shells
        .where((s) => s.mounted && (ModalRoute.of(s.context)?.isFirst ?? false))
        .firstOrNull;
    if (shell == null || !shell._visible().contains(id)) return false;
    Navigator.of(context).popUntil((r) => r.isFirst);
    shell._select(id);
    return true;
  }

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  String _tab = 'today';

  String _tabLabel(String id) => switch (id) {
    'today' => tr.homeToday,
    'words' => tr.homeTabWords,
    'learn' => tr.homeSectionLearn,
    _ => tr.homeSectionYou,
  };

  bool _changesChecked = false;

  /// First start of a new version, for someone who has played before: lists
  /// what changed in it, once (as the old home does).
  Future<void> _maybeShowChanges() async {
    try {
      if (_changesChecked || !appState.loaded || !appState.canRemember) return;
      _changesChecked = true;
      final returning = appState.seenHowTo || appState.stats.played > 0;
      if (appState.changelogSeen == appVersion) return;
      appState.noteChangelogSeen(appVersion);
      if (!returning || !showWhatsNew) return;
      final lines = await loadChangelog();
      if (lines.isEmpty || !mounted) return;
      showChangelog(context, lines);
    } catch (e) {
      appLog.w('changelog', 'whats new failed ${e.runtimeType}');
    }
  }

  void _select(String id) => setState(() => _tab = id);

  @override
  void dispose() {
    AppShell._shells.remove(this);
    appState.removeListener(_maybeShowChanges);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    AppShell._shells.add(this);
    appState.addListener(_maybeShowChanges);
    _maybeShowChanges();
    // the first run ended with "i know how lexodle works": pick the dailies once
    if (FirstRunSignals.takeChooseDailies()) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !twoModesOpen()) return;
        try {
          showChooseDailies(context);
        } catch (e) {
          appLog.w('first-run', 'dailies sheet failed ${e.runtimeType}');
        }
      });
    }
  }

  /// The tabs the player has been taught: today and you always, words with
  /// my words, and learn once a second mode is open (see ladder.dart); until
  /// then how to play classic is at the end of you.
  List<String> _visible() {
    return [
      'today',
      if (appState.stepOpen('my words')) 'words',
      if (learnTabOpen(appState.level)) 'learn',
      'you',
    ];
  }

  static const _icons = {
    'today': (Icons.today_outlined, Icons.today),
    'words': (Icons.menu_book_outlined, Icons.menu_book),
    'learn': (Icons.school_outlined, Icons.school),
    'you': (Icons.person_outline, Icons.person),
  };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final tabs = _visible();
        final at = tabs.contains(_tab) ? tabs.indexOf(_tab) : 0;
        Widget page(String id) => switch (id) {
          'today' => const TodayPage(key: ValueKey('tab-today')),
          'words' => const WordsPage(key: ValueKey('tab-words')),
          'learn' => KeyedSubtree(
            key: const ValueKey('tab-learn'),
            child: learnGate(builder: (bank) => LearnHomePage(bank: bank)),
          ),
          _ => const YouPage(key: ValueKey('tab-you')),
        };
        return Scaffold(
          // the pages scroll under the frosted tab bar
          extendBody: true,
          body: SafeArea(
            bottom: false,
            child: IndexedStack(
              index: at,
              children: [for (final id in tabs) page(id)],
            ),
          ),
          // flat: the page colour with a hairline above, the tab on show bold
          // with a line in the accent
          bottomNavigationBar: FlatTabBar(
            key: const ValueKey('tabs'),
            ids: tabs,
            labels: [for (final t in tabs) _tabLabel(t)],
            icons: _icons,
            selected: at,
            onSelect: (i) => _select(tabs[i]),
          ),
        );
      },
    );
  }
}
