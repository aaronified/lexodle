import 'dart:async';

import 'package:flutter/material.dart';

import 'app_log.dart';
import 'app_shell.dart' show HomeSwitch;
import 'custom_game.dart';
import 'custom_game_page.dart';
import 'custom_words.dart';
import 'daily.dart';
import 'game.dart';
import 'history.dart';
import 'l10n/tr.dart';
import 'liar.dart' show liarTries;
import 'liar_page.dart';
import 'link_gate.dart' show LinkNote;
import 'main.dart';
import 'modes.dart';
import 'multi_game.dart';
import 'played_page.dart';
import 'players.dart';
import 'players_ui.dart';
import 'share_link.dart' show playedGameOf;
import 'ui.dart';
import 'versus_game.dart';
import 'words.dart';

/// The page of a versus, by its ID: a link to one joins it, after a sign-in
/// when there is none. One not played yet is played (a live one from its lobby),
/// a finished one opens as it ended.
class VersusGate extends StatefulWidget {
  const VersusGate(this.id, {super.key});
  final String id;

  @override
  State<VersusGate> createState() => _VersusGateState();
}

class _VersusGateState extends State<VersusGate> {
  VersusGame? _game;
  Widget? _page;
  String? _why;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  @override
  void dispose() {
    _game?.removeListener(_begin);
    _game?.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    try {
      if (!await askSignIn(context)) return _fail(null);
      var (asked, v) = await players.openVersus(widget.id);
      if (v != null && !v.joined && !v.over) {
        (asked, v) = await players.openVersus(widget.id, join: true);
      }
      if (!mounted) return;
      if (v == null) {
        return _fail(
          asked == Asked.refused ? tr.playersNeedsUpdate : askedText(asked),
        );
      }
      if (v.over && !v.done) return _fail(tr.playersVersusOver);
      if (v.isCustom) return await _openCustom(v);
      final puzzle = VersusPuzzle.parse(v.puzzle, v.mode);
      final language = (await WordBank.languages())
          .where((l) => l.code == v!.lang)
          .firstOrNull;
      if (puzzle == null ||
          language == null ||
          !versusMode(v.mode, live: v.live)) {
        return _fail(tr.playersNeedsUpdate);
      }
      var bank = await versusBank(language, v.mode);
      if (!mounted) return;
      // (a word of a newer list still plays)
      for (final w in puzzle.answers) {
        bank = bank.withWord(w);
      }
      final game = VersusGame(v, players);
      _game = game;
      _make = () =>
          v!.done ? _ended(bank, puzzle, game) : _playing(bank, puzzle, game);
      game.addListener(_begin);
      _begin();
      setState(() {});
    } catch (e) {
      appLog.w('versus', 'could not open one: ${e.runtimeType}');
      if (mounted) _fail(tr.playersCannot);
    }
  }

  /// The same for one of a custom mode, whose page also shows how it ended.
  Future<void> _openCustom(Versus v) async {
    final puzzle = v.custom;
    final language = (await WordBank.languages())
        .where((l) => l.code == v.lang)
        .firstOrNull;
    if (puzzle == null ||
        language == null ||
        (v.live && puzzle.mode.run) ||
        !CustomWords.knows(puzzle.mode, v.lang)) {
      return _fail(tr.playersNeedsUpdate);
    }
    var words = await CustomWords.load(
      language,
      guesses: puzzle.mode.guesses,
      targets: puzzle.mode.targets,
    );
    if (!mounted) return;
    // (a word of a newer list still plays)
    words = words.withWords([...puzzle.answers, ...puzzle.given]);
    final game = VersusGame(v, players);
    _game = game;
    _make = () => CustomGamePage(
      words: words,
      mode: puzzle.mode,
      puzzle: puzzle,
      versus: game,
      replay: v.done
          ? v.players.first.game?.sender.guesses ?? const []
          : const [],
      over: v.done,
    );
    game.addListener(_begin);
    _begin();
    setState(() {});
  }

  Widget Function()? _make;

  /// Turns the lobby into the game, once it can be played.
  void _begin() {
    final game = _game;
    if (_page != null || game == null || !mounted) return;
    if (game.begun || game.versus.done) setState(() => _page = _make!());
  }

  /// Back to the page it was opened from, or home, and says why.
  void _fail(String? why) {
    if (!mounted) return;
    if (Navigator.canPop(context)) {
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      if (why != null) showToastOn(messenger, why);
    } else {
      setState(() => _why = why ?? '');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_page case final page?) return page;
    if (_why case final why?) {
      return why.isEmpty
          ? const HomeSwitch()
          : LinkNote(text: why, child: const HomeSwitch());
    }
    if (_game case final game?) return LiveLobby(game);
    return Scaffold(
      appBar: AppBar(),
      body: Center(child: Caption(tr.gameLoading)),
    );
  }
}

/// The game page of a versus not played yet: an ordinary scored game, counted
/// once, that goes on where it was left.
Widget _playing(WordBank bank, VersusPuzzle p, VersusGame game) {
  final mode = game.versus.mode;
  final limit = game.live ? liveTime : null;
  if (mode == GameMode.liar) {
    return LiarPage(
      bank: bank,
      answer: p.answers.single,
      linkKey: game.linkKey,
      draw: versusDraw(mode),
      versus: game,
    );
  }
  return mode.multi
      ? MultiGamePage(
          bank: bank,
          linkKey: game.linkKey,
          daily: DailyMulti(
            '',
            mode,
            p.answers,
            length: p.length,
            tries: p.tries,
          ),
          draw: versusDraw(mode),
          limit: limit,
          versus: game,
        )
      : GamePage(
          bank: bank,
          mode: mode,
          linkKey: game.linkKey,
          hearts: dailyHearts,
          daily: Daily('', p.answers.single, length: p.length, tries: p.tries),
          draw: versusDraw(mode),
          limit: limit,
          versus: game,
        );
}

/// A versus you finished, as it ended: from the history, or when it was played
/// on a device whose history is not here, from what the server has of it.
Widget _ended(WordBank bank, VersusPuzzle p, VersusGame game) {
  final v = game.versus;
  final counted = appState.linkGames.counted[game.linkKey];
  final row =
      (counted == null ? null : appState.history.byId(counted)) ??
      playedGameOf(
        appState.history,
        lang: v.lang,
        mode: v.mode,
        length: p.length,
        tries: v.mode == GameMode.liar ? liarTries : p.tries,
        answers: p.answers,
      );
  final mine = v.players.first.game?.sender.guesses ?? const <String>[];
  final page = playedGamePage(
    bank,
    appState.history,
    row ??
        GameRow(
          id: 0,
          at: v.ends.millisecondsSinceEpoch,
          lang: v.lang,
          mode: v.mode,
          length: p.length,
          tries: p.tries,
          pool: bank.answers(p.length).length,
          answers: p.answers,
          won: v.players.first.score != null,
          draw: versusDraw(v.mode),
        ),
    words: row == null ? mine : null,
    linkKey: game.linkKey,
    limit: game.live ? liveTime : null,
    versus: game,
  );
  return page ?? _playing(bank, p, game);
}

/// Opens the link that asks a player to be a friend: asks them, or accepts, and
/// shows the friends.
class FriendGate extends StatefulWidget {
  const FriendGate(this.id, {super.key});
  final String id;

  @override
  State<FriendGate> createState() => _FriendGateState();
}

class _FriendGateState extends State<FriendGate> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_ask()));
  }

  Future<void> _ask() async {
    try {
      if (!await askSignIn(context) || !mounted) return;
      await players.loadMe();
      // (your own link shows your own page)
      if (widget.id == players.id || !mounted) return;
      final asked = await players.askFriend(widget.id);
      if (!mounted) return;
      final friend =
          players.friends?.friends.any((f) => f.face.id == widget.id) ?? false;
      showToast(
        context,
        asked == Asked.gone
            ? tr.playersNoSuch
            : asked != Asked.done
            ? askedText(asked)
            : friend
            ? tr.playersNowFriends
            : tr.playersAskedToast,
      );
    } catch (e) {
      appLog.w('friends', 'could not open a link: ${e.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: players,
    builder: (context, _) =>
        players.signedIn ? const FriendsPage() : const HomeSwitch(),
  );
}
