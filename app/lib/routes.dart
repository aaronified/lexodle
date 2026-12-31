import 'app_shell.dart';

import 'package:flutter/material.dart';

import 'motion.dart';

import 'achievements_page.dart';
import 'blitz_page.dart';
import 'clue_page.dart';
import 'liar_page.dart';
import 'daily.dart';
import 'diy.dart';
import 'first_run/first_run_flow.dart' show practiceRoute;
import 'equations.dart';
import 'drill_page.dart';
import 'game.dart';
import 'history_page.dart';
import 'learn.dart';
import 'guess_page.dart';
import 'learn_guide.dart';
import 'master_game.dart' show MasterKind;
import 'master_page.dart';
import 'learn_home.dart';
import 'learn_log.dart';
import 'link_gate.dart';
import 'mode_settings_page.dart';
import 'opening_page.dart';
import 'sequence_page.dart';
import 'styles_page.dart';
import 'licences_page.dart';
import 'how_to.dart';
import 'main.dart';
import 'multi_game.dart';
import 'multi_review.dart';
import 'review.dart';
import 'game_modes_dialog.dart';
import 'players_ui.dart';
import 'playstyle_card.dart';
import 'page_sheet.dart';
import 'puzzle.dart';
import 'reminders_page.dart';
import 'settings_page.dart';
import 'share_link.dart';
import 'solver_hub.dart';
import 'versus_gate.dart';
import 'tiles_page.dart';
import 'ui.dart';
import 'geography.dart';
import 'modes.dart';
import 'collected_word_page.dart';
import 'collection.dart';
import 'custom_page.dart';
import 'players.dart';
import 'saved_words.dart';
import 'word_page.dart';
import 'words.dart';
import 'words_page.dart';
import 'l10n/tr.dart';

/// Every screen has an address, so the browser's refresh and back buttons work
/// as they do on any site. The web build uses the hash strategy
/// (`index.html#/play`), which needs no server rewrite, so it also works on a
/// static host; on Android the same names drive the ordinary back stack.
///
/// Addresses nest: `/play/review` sits on `/play`, which sits on `/`. A page
/// opened by address (a refresh or a shared link) is built with those parents
/// under it, so back goes where it would have gone.
class Routes {
  const Routes._();
  static const home = '/';
  // the first game played again from the you tab
  static const firstGame = '/first-game';
  static const play = '/play';
  static const daily = '/daily';
  static const puzzle = '/puzzle';
  static const history = '/history';
  static const review = '/play/review';
  static const solver = '/solver';
  static const learn = '/learn';
  static const learnFree = '/learn/free';
  static const learnChoose = '/learn/choose';
  static const learnClosing = '/learn/closing';
  static const learnClue = '/learn/clue';
  static const learnOpening = '/learn/opening';
  static const learnSequence = '/learn/sequence';
  static const learnStyles = '/learn/styles';
  static const learnGuide = '/learn/guide';
  static const learnMaster = '/learn/master';
  static const learnGuess = '/learn/guess';
  static const achievements = '/achievements';
  static const mastery = '/achievements/mastery';
  static const howTo = '/how-to';
  static const settings = '/settings';
  static const gameModes = '/game-modes';
  static const modeSettings = '/mode-settings';
  static const customModes = '/custom';
  static const diy = '/diy';
  static const playstyle = '/playstyle';
  static const about = '/about';
  static const words = '/words';
  static const reminders = '/reminders';
  static const tiles = '/tiles';
  static const leaderboard = '/leaderboard';
  static const friends = '/friends';

  /// The versus games, or with an ID (`/versus?id=…`, the link of one) that one.
  static const versus = '/versus';

  /// The link that asks a player to be a friend (`/friend?id=…`).
  static const friend = '/friend';

  /// One saved word; it travels as the route's argument, so an address alone
  /// shows the list instead.
  static const word = '/words/entry';

  /// One collected word, which travels as a [CollectedRef].
  static const collected = '/words/collected';
}

/// The argument that tells the how-to page it is the first-visit onboarding.
const onboardingArgument = 'onboarding';

/// The route inside an address. A link opened by the Android app arrives as
/// the whole address, `https://…/lexodle/#/puzzle?l=en…`, and the route is
/// its fragment; a plain route (`/puzzle?l=en…`) is its own.
String routeOf(String? raw) {
  final uri = Uri.tryParse(raw ?? '/');
  if (uri == null) return '/';
  if (uri.fragment.startsWith('/')) return uri.fragment;
  return uri.hasScheme ? '/' : raw ?? '/';
}

/// The page a link the app cannot open lands on: [screen], with a note that
/// the link could not be opened when the link had a query (a page opened from
/// inside the app has none).
Widget _linkFallback(Uri uri, Widget screen) =>
    uri.query.isEmpty ? screen : LinkNote(text: tr.homeBadLink, child: screen);

/// The page of an ordinary game of [mode] in [bank]'s language.
Widget freePage(WordBank bank, GameMode mode) => switch (mode) {
  GameMode.liar => LiarPage(bank: bank),
  GameMode.blitz => BlitzPage(bank: bank),
  _ when mode.multi => MultiGamePage(bank: bank),
  _ => GamePage(bank: bank, mode: mode),
};

/// The page of a daily of [dailyMode] in [bank]'s language: today's, or the
/// day [day] names (played as practice, as an ordinary game after its day, or
/// played back from the history).
Widget dailyPage(WordBank bank, GameMode dailyMode, DailyDay? day) {
  // (no daily before its first day: an address or a notification cannot open
  // one early)
  if (!dailyMode.hasDailyOn(day?.date ?? dailyDate()))
    return const HomeSwitch();
  // (the words of the day's own pool, not of today's)
  bank = bank.on(day?.date ?? dailyDate());
  // a day whose save is gone is played back from the history
  final back = day != null && day.replay.isNotEmpty && day.answers.isNotEmpty;
  if (dailyMode.multi) {
    final m = back
        ? DailyMulti(
            day.date,
            dailyMode,
            day.answers,
            length: day.length,
            tries: day.tries,
          )
        : DailyMulti.of(bank, dailyMode, day?.date);
    // (an answer of a day before the words that are no words were
    // taken out is still a guess for that day)
    var b = bank;
    for (final a in m?.answers ?? const <String>[]) {
      b = b.withWord(a);
    }
    return m == null
        ? const HomeSwitch()
        : MultiGamePage(
            bank: b,
            daily: m,
            practice: back || (day?.practice ?? false),
            past: day?.past ?? false,
            replay: back ? day.replay : const [],
          );
  }
  if (dailyMode == GameMode.liar) {
    return liarDailyPage(bank, day) ?? const HomeSwitch();
  }
  if (dailyMode == GameMode.blitz) {
    return blitzDailyPage(bank, day) ?? const HomeSwitch();
  }
  // (the equations of the day's own pool, not of today's)
  if (dailyMode == GameMode.equations) {
    bank = Equations.bankFor(bank, day?.date);
  }
  final d = back
      ? Daily(
          day.date,
          day.answers.first,
          length: day.length,
          tries: day.tries,
          given: day.given,
        )
      : Daily.of(bank, day?.date, dailyMode);
  return d == null
      ? const HomeSwitch()
      : GamePage(
          bank: d.answer.isEmpty ? bank : bank.withWord(d.answer),
          daily: d,
          mode: dailyMode,
          practice: back || (day?.practice ?? false),
          past: day?.past ?? false,
          replay: back ? day.replay : const [],
        );
}

Route<dynamic> onGenerateRoute(RouteSettings settings) {
  final full = routeOf(settings.name);
  settings = RouteSettings(name: full, arguments: settings.arguments);
  var name = Uri.tryParse(full)?.path ?? '/';
  // a learn address names its mode (/equations/learn/free): opening it browses
  // that mode in learn (the free play mode stays as it is), and the page is the
  // same as the plain /learn/free
  final segs = name.split('/').where((p) => p.isNotEmpty).toList();
  final named = segs.length >= 2 && segs[1] == 'learn'
      ? GameMode.values.where((m) => m.name == segs[0]).firstOrNull
      : null;
  if (named != null) {
    appState.setLearnMode(named);
    name = '/${segs.skip(1).join('/')}';
  }
  // the settings keep the name they were opened with, a learn page with its
  // mode in front, so each mode's learn pages have addresses of their own
  final s = RouteSettings(
    name: name == Routes.learn || name.startsWith('${Routes.learn}/')
        ? '/${appState.learnMode.name}$name'
        : name,
    arguments: settings.arguments,
  );
  Route<dynamic> page(Widget w) =>
      AppPageRoute<void>(settings: s, builder: (_) => w);
  // a sheet from the bottom, up to just below the top bar
  Route<dynamic> sheet(Widget w) =>
      PageSheetRoute<void>(settings: s, builder: (_) => w);
  switch (name) {
    case Routes.play:
      return page(
        BankGate(
          places: appState.mode == GameMode.themed,
          equations: appState.mode == GameMode.equations,
          builder: (bank) => freePage(bank, appState.mode),
        ),
      );
    case Routes.daily:
      // today's word for the saved language, at the fixed daily difficulty.
      // each mode has a daily of its own: the route argument names it, and
      // the mode in view (the free play one) is only the default
      final arg = settings.arguments;
      final day = arg is DailyDay ? arg : null;
      final dailyMode = day != null
          ? day.mode
          : arg is GameMode
          ? arg
          : appState.mode;
      return page(
        BankGate(
          places: dailyMode == GameMode.themed,
          equations: dailyMode == GameMode.equations,
          builder: (bank) => dailyPage(bank, dailyMode, day),
        ),
      );
    case Routes.diy:
      // a made wordle opened by a link, or the screen that makes one
      final diyUri = Uri.tryParse(settings.name ?? '') ?? Uri();
      final diy = DiyPuzzle.parse(diyUri);
      return page(
        diy == null
            ? _linkFallback(diyUri, const DiyPage())
            : DiyGate(
                puzzle: diy,
                sender: LinkSender.parse(diyUri.queryParameters),
              ),
      );
    case Routes.puzzle:
      // a game named by a link (#284): a daily by its date, any other game
      // by its words; with its sender, when the link names one
      final uri = Uri.tryParse(settings.name ?? '') ?? Uri();
      final puzzle = Puzzle.parse(uri);
      final sender = LinkSender.parse(uri.queryParameters);
      return page(
        puzzle == null
            ? _linkFallback(uri, const HomeSwitch())
            : puzzle.isDaily
            ? DailyLinkGate(puzzle: puzzle, sender: sender)
            : PuzzleGate(puzzle: puzzle, sender: sender),
      );
    case Routes.history:
      return sheet(const HistoryPage());
    case Routes.words:
      return page(const WordsPage(back: true));
    case Routes.collected:
      final ref = settings.arguments;
      return page(
        ref is CollectedRef ? CollectedWordPage(ref: ref) : const WordsPage(),
      );
    case Routes.word:
      final entry = settings.arguments;
      return page(
        entry is SavedWord ? WordPage(entry: entry) : const WordsPage(),
      );
    case Routes.review:
      final record = settings.arguments;
      // a finished game cannot be rebuilt from an address
      return record is GameRecord
          ? page(ReviewPage(record: record))
          : record is MultiRecord
          ? page(MultiReviewPage(record: record))
          : page(const HomeSwitch());
    case Routes.learn:
      return page(learnGate(builder: (bank) => LearnHomePage(bank: bank)));
    case Routes.learnFree:
      return page(
        learnGate(
          page: 'free',
          builder: (bank) => LearnPage(bank: bank),
        ),
      );
    case Routes.learnChoose:
      return page(
        learnGate(
          page: 'choose',
          builder: (bank) => DrillPage(bank: bank),
        ),
      );
    case Routes.learnClue:
      return page(
        learnGate(
          page: 'clue',
          builder: (bank) => CluePage(bank: bank),
        ),
      );
    case Routes.learnClosing:
      return page(
        learnGate(
          page: 'closing',
          builder: (bank) => DrillPage(bank: bank, kind: LearnKind.closing),
        ),
      );
    case Routes.learnOpening:
      return page(
        learnGate(
          page: 'opening',
          builder: (bank) => OpeningPage(bank: bank),
        ),
      );
    case Routes.learnSequence:
      return page(
        learnGate(
          page: 'sequence',
          builder: (bank) => SequencePage(bank: bank),
        ),
      );
    case Routes.learnGuide:
      return page(ModeGuidePage(mode: appState.learnMode));
    case Routes.learnMaster:
      return page(
        learnGate(
          page: 'master',
          builder: (bank) => MasterPage(
            bank: bank,
            kind: switch (appState.learnMode) {
              GameMode.blind => MasterKind.blind,
              GameMode.mastermind => MasterKind.mastermind,
              _ => MasterKind.classic,
            },
          ),
        ),
      );
    case Routes.learnGuess:
      return page(
        learnGate(
          page: 'guess',
          builder: (bank) => GuessPage(bank: bank),
        ),
      );
    case Routes.learnStyles:
      return page(
        learnGate(
          page: 'styles',
          builder: (bank) => StylesPage(bank: bank),
        ),
      );
    case Routes.solver:
      // the learn tab names its mode; everywhere else opens on free play's
      final mode = settings.arguments;
      return page(SolverHubPage(mode: mode is GameMode ? mode : null));
    case Routes.achievements:
      return sheet(const AchievementsPage());
    case Routes.mastery:
      return page(const MasteryPage());
    case Routes.howTo:
      return page(
        HowToPage(onboarding: settings.arguments == onboardingArgument),
      );
    case Routes.settings:
      return sheet(const SettingsPage());
    case Routes.modeSettings:
      return sheet(const ModeSettingsPage());
    case Routes.customModes:
      // (from the new versus sheet of a player, who is kept for the versus)
      final player = settings.arguments;
      return sheet(
        CustomModesPage(with_: player is PlayerFace ? player : null),
      );
    case Routes.gameModes:
      return sheet(const GameModesDialog());
    case Routes.playstyle:
      return sheet(const PlaystylePage());
    case Routes.reminders:
      return sheet(const RemindersPage());
    case Routes.tiles:
      return sheet(const TilesPage());
    case Routes.leaderboard:
      return sheet(const LeaderboardPage());
    case Routes.friends:
      return sheet(const FriendsPage());
    case Routes.versus:
      final id = Uri.tryParse(full)?.queryParameters['id'];
      return id == null ? sheet(const VersusPage()) : page(VersusGate(id));
    case Routes.friend:
      final id = Uri.tryParse(full)?.queryParameters['id'];
      return id == null ? page(const HomeSwitch()) : page(FriendGate(id));
    case Routes.about:
      return sheet(const LicencesPage());
    case Routes.firstGame:
      return practiceRoute();
    default:
      return page(const HomeSwitch());
  }
}

/// The routes to start with for an address: its parents first, so back works.
/// A review is built only from a finished game, so by address it is just home.
List<Route<dynamic>> onGenerateInitialRoutes(String initialAddress) {
  final initial = routeOf(initialAddress);
  final path = Uri.tryParse(initial)?.path ?? '/';
  if (path == Routes.review) {
    return [onGenerateRoute(const RouteSettings(name: Routes.home))];
  }
  var parts = path.split('/').where((p) => p.isNotEmpty).toList();
  // a learn address names its mode: /equations/learn/free
  if (parts.length >= 2 &&
      parts[1] == 'learn' &&
      GameMode.values.any((m) => m.name == parts[0])) {
    final m = GameMode.values.firstWhere((m) => m.name == parts[0]);
    appState.setLearnMode(m);
    parts = parts.skip(1).toList();
  }
  final query = Uri.tryParse(initial)?.query ?? '';
  return [
    onGenerateRoute(const RouteSettings(name: Routes.home)),
    for (var i = 1; i <= parts.length; i++)
      if (_known.contains('/${parts.take(i).join('/')}'))
        onGenerateRoute(
          RouteSettings(
            // the last page keeps its query: a puzzle link is all in it
            name:
                '/${parts.take(i).join('/')}'
                '${i == parts.length && query.isNotEmpty ? '?$query' : ''}',
          ),
        ),
  ];
}

const _known = {
  Routes.diy,
  Routes.play,
  Routes.daily,
  Routes.puzzle,
  Routes.history,
  Routes.mastery,
  Routes.solver,
  Routes.learn,
  Routes.learnFree,
  Routes.learnChoose,
  Routes.learnClosing,
  Routes.learnClue,
  Routes.learnOpening,
  Routes.learnSequence,
  Routes.learnStyles,
  Routes.learnGuide,
  Routes.learnMaster,
  Routes.learnGuess,
  Routes.achievements,
  Routes.howTo,
  Routes.settings,
  Routes.gameModes,
  Routes.modeSettings,
  Routes.customModes,
  Routes.playstyle,
  Routes.about,
  Routes.versus,
  Routes.friend,
  Routes.words,
  Routes.reminders,
  Routes.tiles,
};

/// Loads the word list of the saved language before building a screen that
/// needs it, waiting first for the saved settings, since a page opened by
/// address (a refresh) starts before they are read.
/// The gate of a learn page: the words of the mode in view (the equations, the
/// places, or the words of the language).
Widget learnGate({
  required Widget Function(WordBank bank) builder,
  String? page,
}) => BankGate(
  equations: appState.learnMode == GameMode.equations,
  places: appState.learnMode == GameMode.themed,
  builder: (bank) => _LearnTitle(page: page, child: builder(bank)),
);

/// Names the tab for the learn page on top, and keeps the page's state whether
/// it is on top or not. A popup opened over the page takes it off the top, and
/// the page must not be rebuilt from nothing then (it was: its game was reset
/// whenever a dialog opened or closed), so the page sits under a global key
/// that follows it in and out of the [Title].
class _LearnTitle extends StatefulWidget {
  const _LearnTitle({required this.page, required this.child});
  final String? page;
  final Widget child;

  @override
  State<_LearnTitle> createState() => _LearnTitleState();
}

class _LearnTitleState extends State<_LearnTitle> {
  final _key = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final page = KeyedSubtree(key: _key, child: widget.child);
    // only the page on top names the tab: the pages under it (a learn page
    // under the guide) are built later, when their words have come, and would
    // otherwise rename it
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return page;
    return Title(
      // the tab says where you are: classic/learn, equations/learn/opening
      title:
          '${appState.learnMode.name}/learn${widget.page == null ? '' : '/${widget.page}'}',
      color: Theme.of(context).colorScheme.surface,
      child: page,
    );
  }
}

class BankGate extends StatefulWidget {
  const BankGate({
    super.key,
    required this.builder,
    this.places = false,
    this.equations = false,
    this.lang,
    this.bare = false,
  });
  final Widget Function(WordBank bank) builder;

  /// Waits without a header of its own (when it sits inside a page that has
  /// one).
  final bool bare;

  /// The language code to load instead of the saved one.
  final String? lang;

  /// Whether the words are the equations of the equations mode.
  final bool equations;

  /// Whether the words are the place names of the themed wordle, in English.
  final bool places;

  @override
  State<BankGate> createState() => _BankGateState();
}

class _BankGateState extends State<BankGate> {
  Future<WordBank>? _bank;

  Future<WordBank> _load() async {
    final langs = await WordBank.languages();
    if (widget.places) {
      return Geography.load(langs.firstWhere((l) => l.code == 'en'));
    }
    final lang = langs.firstWhere(
      (l) => l.code == (widget.lang ?? appState.lang),
      orElse: () => langs.first,
    );
    return widget.equations ? Equations.load(lang) : WordBank.load(lang);
  }

  Widget _waiting(String text) => Scaffold(
    appBar: widget.bare ? null : AppBar(),
    body: Center(child: Caption(text)),
  );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        if (!appState.loaded) return _waiting(tr.gameLoading);
        return FutureBuilder<WordBank>(
          future: _bank ??= _load(),
          builder: (context, snap) {
            if (snap.hasError) return _waiting(tr.homeCouldNotLoadWords);
            final bank = snap.data;
            return bank == null
                ? _waiting(tr.gameLoading)
                // (a page held across [dailyEquationNoTimesZeroFrom] or
                // [dailyPlainFrom] gets the pool of the new day)
                : widget.builder(
                    widget.equations
                        ? Equations.bankFor(bank)
                        : bank.on(dailyDate()),
                  );
          },
        );
      },
    );
  }
}

/// Opens the puzzle a link names: loads the language it is in (whatever the
/// player's own language is), then plays it as an ordinary scored game, once; a
/// puzzle already played on this phone opens as it ended, from the history
/// (#284). A language the app does not have goes home.
class PuzzleGate extends StatefulWidget {
  const PuzzleGate({super.key, required this.puzzle, this.sender});
  final Puzzle puzzle;

  /// Who sent the link, when it names them.
  final LinkSender? sender;

  @override
  State<PuzzleGate> createState() => _PuzzleGateState();
}

class _PuzzleGateState extends State<PuzzleGate> {
  late final Future<WordBank?> _bank = _load();

  /// The page, settled once the words are known: a game played before must
  /// not turn into its review when this one ends.
  Widget? _page;

  Future<WordBank?> _load() async {
    final langs = await WordBank.languages();
    final found = langs.where((l) => l.code == widget.puzzle.lang);
    if (found.isEmpty) return null;
    // a themed puzzle's word is a place, not a word of the list
    return widget.puzzle.mode == GameMode.themed
        ? Geography.load(found.first)
        : widget.puzzle.mode == GameMode.equations
        ? Equations.load(found.first)
        : WordBank.load(found.first);
  }

  Widget _waiting(String text) => Scaffold(
    appBar: AppBar(),
    body: Center(child: Caption(text)),
  );

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<WordBank?>(
      future: _bank,
      builder: (context, snap) {
        if (snap.hasError) return _waiting(tr.homeCouldNotLoadWords);
        if (snap.connectionState != ConnectionState.done) {
          return _waiting(tr.gameLoading);
        }
        final bank = snap.data;
        if (bank == null) return const HomeSwitch();
        return _page ??= _pageOf(bank);
      },
    );
  }

  Widget _pageOf(WordBank bank) {
    final p = widget.puzzle;
    final answers = p.answersIn(bank);
    if (answers == null || answers.isEmpty) return const HomeSwitch();
    keepSender(
      wordsGameKey(
        p.lang,
        p.mode,
        length: p.length,
        tries: p.tries,
        answers: answers,
      ),
      widget.sender,
    );
    // (a link made with a word since taken out of the list still plays)
    for (final a in answers) {
      bank = bank.withWord(a);
    }
    final all = bank;
    // a mastermind of free play has no limit: the tries of the link are those
    // the sender took
    final tries = p.mode == GameMode.mastermind ? 0 : p.tries;
    return linkGamePage(
      all,
      mode: p.mode,
      length: p.length,
      tries: p.tries,
      answers: answers,
      shown: p.guesses.isNotEmpty,
      play: (linkKey) => p.mode == GameMode.liar
          ? LiarPage(
              bank: all,
              answer: answers.first,
              practice: linkKey == null,
              linkKey: linkKey,
              replay: p.guesses,
              draw: p.draw,
            )
          : p.mode.multi
          ? MultiGamePage(
              bank: all,
              practice: linkKey == null,
              linkKey: linkKey,
              replay: p.guesses,
              draw: p.draw,
              daily: DailyMulti(
                '',
                p.mode,
                answers,
                length: p.length,
                tries: tries,
              ),
            )
          : GamePage(
              bank: all,
              mode: p.mode,
              practice: linkKey == null,
              linkKey: linkKey,
              replay: p.guesses,
              draw: p.draw,
              daily: Daily(
                '',
                answers.first,
                length: p.length,
                tries: tries,
                given: p.given,
              ),
            ),
    );
  }
}
