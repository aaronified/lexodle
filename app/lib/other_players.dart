import 'package:flutter/foundation.dart';

import 'app_log.dart';
import 'compare_section.dart' show CompareNumbers;
import 'google_account.dart';
import 'l10n/tr.dart';
import 'main.dart';
import 'modes.dart';
import 'players.dart';
import 'sender_marks.dart';
import 'share_link.dart';
import 'stats.dart' show GroupNumbers, Groups;
import 'versus_game.dart';

/// The others who played the game of a page: the friends who finished the same
/// daily, whoever sent it by link, the players of a versus, and the numbers of
/// everyone. It tells the page when more is known.
class OtherPlayers extends ChangeNotifier {
  OtherPlayers({
    required this._lang,
    required this._mode,
    required List<LinkSender> Function() linked,
    String date = '',
    this.versus,
  }) : _date = date,
       _linked = linked() {
    _read();
    versus?.addListener(_changed);
    if (date.isNotEmpty) {
      players.addListener(_changed);
      _stats = socialStats.group(_lang, _mode, date);
      socialStats.addListener(_counted);
    }
  }

  /// Those of a game that is not the player's: none.
  OtherPlayers.none()
    : _lang = '',
      _mode = GameMode.classic,
      _date = '',
      _linked = const [],
      versus = null;

  final String _lang;
  final GameMode _mode;

  /// The day of a daily that counts as the day's, or ''.
  final String _date;
  final List<LinkSender> _linked;
  final VersusGame? versus;

  /// Who is shown on the strip, the board and in "how you compare": a new list
  /// whenever it changes.
  List<LinkSender> senders = const [];

  /// The numbers of those the server gave them of.
  Map<LinkSender, CompareNumbers> known = const {};
  EveryoneNumbers? everyone;

  /// What the results of the friends and of everyone add up to.
  Groups<GroupNumbers> get stats => _stats ?? const Groups();
  Groups<GroupNumbers>? _stats;

  void _counted() {
    final now = socialStats.group(_lang, _mode, _date);
    if (identical(now, _stats)) return;
    _stats = now;
    notifyListeners();
  }

  /// What the strip calls them; null for those who sent the game.
  String? get label => versus != null
      ? tr.playersVersus
      : known.isNotEmpty
      ? tr.playersFriends
      : null;

  /// What the strip says of a player of a versus who has no result to show.
  Map<String, String>? get states {
    final v = versus?.versus;
    if (v == null) return null;
    return {
      for (final (i, p) in v.players.indexed)
        if (!p.face.you && p.game == null)
          p.face.senderId(i): p.done ? tr.playersDone : tr.playersNotYet,
    };
  }

  bool get comparable =>
      everyone != null || senders.any((s) => s.guesses.isNotEmpty);

  /// Whether to say, at the end of a daily, that signing in shows the others.
  bool get offersSignIn =>
      _date.isNotEmpty &&
      !players.signedIn &&
      GoogleAccount.offered &&
      appState.stepOpen('friends');

  Object? _was;
  bool _wasOver = false;

  void _changed() {
    try {
      final now = versus?.versus ?? _standing;
      if (identical(now, _was)) {
        // (the strip and the end line of a live one follow it by themselves)
        final over = versus?.themOver ?? false;
        if (over != _wasOver) notifyListeners();
        _wasOver = over;
        return;
      }
      _read();
      notifyListeners();
      // (the player's own result is in now, and the others can be added up)
      if (_standing != null) socialStats.loadGroup(_lang, _mode, _date);
    } catch (e) {
      appLog.w('players', 'could not show the others: ${e.runtimeType}');
    }
  }

  Standing? get _standing => _date.isEmpty
      ? null
      : players.standing(dailyGameKey(_lang, _mode, _date));

  void _read() {
    final v = versus?.versus;
    final s = _standing;
    _was = v ?? s;
    final games = v != null
        ? [for (final p in v.others) ?p.game]
        : s?.friends ?? const <PlayerGame>[];
    known = {for (final g in games) g.sender: g.numbers};
    everyone = s?.everyone;
    if (v != null) {
      senders = [
        for (final (i, p) in v.players.indexed)
          if (!p.face.you) p.game?.sender ?? p.face.sender(i),
      ];
      return;
    }
    final seen = {
      for (final g in games)
        if (g.sender.guesses.isNotEmpty) g.sender.guesses.join(' '),
    };
    senders = [
      ...known.keys,
      // (a friend who also sent the link is there once)
      for (final l in _linked)
        if (!seen.contains(l.guesses.join(' '))) l,
    ];
  }

  /// The daily is over here: how did it go for the others?
  void finished() {
    if (_date.isEmpty) return;
    players.loadStanding(_lang, _mode, _date);
    socialStats.loadGroup(_lang, _mode, _date);
  }

  SenderMarks? _marks;
  List<LinkSender>? _marked;

  /// The marks on the board of the tries the others ended on, made once for
  /// each list of them.
  SenderMarks marks(SenderMarks Function(List<LinkSender> senders) make) {
    if (identical(_marked, senders)) return _marks!;
    _marked = senders;
    return _marks = make(senders);
  }

  @override
  void dispose() {
    versus?.removeListener(_changed);
    players.removeListener(_changed);
    socialStats.removeListener(_counted);
    super.dispose();
  }
}
