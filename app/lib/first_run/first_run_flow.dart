import 'package:flutter/material.dart';

import '../motion.dart';

import '../app_log.dart';
import '../main.dart' show appState;
import '../modes.dart';
import 'first_game_page.dart';
import 'first_run_state.dart';
import 'gateway_page.dart';
import 'language_theme_page.dart';
import 'lex_step_page.dart';
import 'modes_offer_page.dart';
import 'mode_lesson_page.dart';
import 'modes_tour_page.dart';
import 'sign_in_page.dart';

/// The screens of the first run, each as a builder, so a test can put fakes in
/// their place. The defaults are the real screens.
class FirstRunScreens {
  const FirstRunScreens({
    this.signIn = _signIn,
    this.language = _language,
    this.game = _game,
    this.gateway = _gateway,
    this.lex = _lex,
    this.offer = _offer,
    this.tour = _tour,
    this.lesson = _lesson,
  });

  /// Signing in, or not: [onNew] for a player with no games yet, [onSkip], and
  /// [onStart] for one who does not wait for theirs.
  final Widget Function(
    VoidCallback onNew,
    VoidCallback onSkip,
    VoidCallback onStart,
  )
  signIn;
  final Widget Function(VoidCallback onStart, VoidCallback onSkip) language;
  final Widget Function(
    VoidCallback onDone,
    VoidCallback onClose,
    bool practice,
  )
  game;
  final Widget Function(VoidCallback onOkay, VoidCallback onReplay) gateway;

  /// Lex, hints and the three scores, after "continue" on the first win.
  final Widget Function(VoidCallback onOkay) lex;

  /// Every mode at once: "learn the modes" ([onLearn], the tour) or "skip"
  /// ([onSkip], once the player is sure).
  final Widget Function(VoidCallback onLearn, VoidCallback onSkip) offer;
  final Widget Function(void Function(GameMode) onLearn, VoidCallback onDone)
  tour;
  final Widget Function(GameMode mode, VoidCallback onDone) lesson;

  static Widget _signIn(VoidCallback a, VoidCallback b, VoidCallback c) =>
      SignInPage(onNew: a, onSkip: b, onStart: c);
  static Widget _language(VoidCallback onStart, VoidCallback onSkip) =>
      LanguageThemePage(onStart: onStart, onSkip: onSkip);
  static Widget _game(VoidCallback onDone, VoidCallback onClose, bool p) =>
      FirstGamePage(onDone: onDone, onClose: onClose, practice: p);
  static Widget _gateway(VoidCallback onOkay, VoidCallback onReplay) =>
      GatewayPage(onOkay: onOkay, onReplay: onReplay);
  static Widget _lex(VoidCallback onOkay) => LexStepPage(onOkay: onOkay);
  static Widget _offer(VoidCallback onLearn, VoidCallback onSkip) =>
      ModesOfferPage(onLearn: onLearn, onSkip: onSkip);
  static Widget _tour(void Function(GameMode) onLearn, VoidCallback onDone) =>
      ModesTourPage(onLearn: onLearn, onDone: onDone);

  static Widget _lesson(GameMode mode, VoidCallback onDone) =>
      ModeLessonPage(mode: mode, onDone: onDone);
}

/// The first run: signing in (or not; someone who has games elsewhere goes
/// straight to the app), the language and theme page, the first game, lex and
/// hints (after a win), the gateway,
/// the modes at once and the tour (or skip, straight to the app, as "i know how
/// lexodle works"), the gateway again, then the app. It has its own
/// Navigator, and ends by marking the first run done, which lets the home
/// route show the app.
class FirstRunFlow extends StatefulWidget {
  const FirstRunFlow({
    super.key,
    this.screens = const FirstRunScreens(),
    this.onFinished,
  });

  final FirstRunScreens screens;

  /// Called once the first run is done (it is already saved).
  final VoidCallback? onFinished;

  @override
  State<FirstRunFlow> createState() => _FirstRunFlowState();
}

class _FirstRunFlowState extends State<FirstRunFlow> {
  final _nav = GlobalKey<NavigatorState>();

  // the stages, as route names
  static const _signIn = 'sign-in',
      _language = 'language',
      _game = 'game',
      _gateway = 'gateway',
      _lex = 'lex',
      _offer = 'offer',
      _tour = 'tour';

  FirstRunScreens get _s => widget.screens;

  void _go(String name) {
    try {
      _nav.currentState?.pushReplacementNamed(name);
    } catch (e) {
      appLog.w('first-run', 'navigation failed ${e.runtimeType}');
    }
  }

  void _pop() {
    try {
      _nav.currentState?.pop();
    } catch (e) {
      appLog.w('first-run', 'navigation failed ${e.runtimeType}');
    }
  }

  void _push(Widget page) {
    try {
      _nav.currentState?.push(AppPageRoute<void>(builder: (_) => page));
    } catch (e) {
      appLog.w('first-run', 'navigation failed ${e.runtimeType}');
    }
  }

  void _finish({bool chooseDailies = false}) {
    try {
      FirstRunSignals.chooseDailiesPending = chooseDailies && twoModesOpen();
      appState.setFirstRunStage(2);
      widget.onFinished?.call();
    } catch (e) {
      appLog.w('first-run', 'finish failed ${e.runtimeType}');
    }
  }

  void _gameOver({bool won = false}) {
    try {
      if (appState.firstRunStage < 1) appState.setFirstRunStage(1);
    } catch (e) {
      appLog.w('first-run', 'stage not saved ${e.runtimeType}');
    }
    // "continue" on the win meets lex and hints first; closing goes straight on
    _go(won ? _lex : _gateway);
  }

  void _signInSkipped() {
    appState.markSignInSkipped();
    _go(_language);
  }

  void _skip() {
    try {
      appState.markFirstRunSkipped();
    } catch (e) {
      appLog.w('first-run', 'skip not saved ${e.runtimeType}');
    }
    _finish(chooseDailies: true);
  }

  // the tour is done: Today then shows the same "more opens" card as a skip
  void _markToured() {
    try {
      appState.markFirstRunToured();
    } catch (e) {
      appLog.w('first-run', 'tour not saved ${e.runtimeType}');
    }
  }

  // the game played again from a gateway: back to it when it ends
  void _replay() => _push(_s.game(_pop, _pop, true));

  void _lesson(GameMode m) {
    _push(_s.lesson(m, _pop));
  }

  Widget _screen(String name) => switch (name) {
    _signIn => _s.signIn(() => _go(_language), _signInSkipped, _finish),
    _language => _s.language(() => _go(_game), _skip),
    _game => _s.game(() => _gameOver(won: true), _gameOver, false),
    _lex => _s.lex(() => _go(_gateway)),
    _gateway => _s.gateway(
      // the first gateway goes on to the offer; the one after the tutorial ends
      _after == _tour ? _finish : () => _go(_offer),
      _replay,
    ),
    // skip anyway goes on like "i know how lexodle works": Today then shows
    // what opens as the player plays
    _offer => _s.offer(() => _go(_tour), _skip),
    _ => _s.tour(_lesson, () {
      _after = _tour;
      _markToured();
      _go(_gateway);
    }),
  };

  // set once the tutorial is left: the gateway then lands on Today
  String? _after;

  late final String _start = appState.firstRunStage >= 1
      ? _gateway
      : signInDue()
      ? _signIn
      : _language;

  @override
  Widget build(BuildContext context) => Navigator(
    key: _nav,
    initialRoute: _start,
    onGenerateRoute: (settings) => AppPageRoute<void>(
      settings: settings,
      builder: (_) => _screen(settings.name ?? _language),
    ),
  );
}

/// The first game played again from the you tab: it ends back there.
Route<void> practiceRoute({
  FirstRunScreens screens = const FirstRunScreens(),
}) => AppPageRoute<void>(
  settings: const RouteSettings(name: '/first-game'),
  builder: (context) {
    void back() {
      try {
        Navigator.of(context).pop();
      } catch (e) {
        appLog.w('first-run', 'navigation failed ${e.runtimeType}');
      }
    }

    return screens.game(back, back, true);
  },
);
