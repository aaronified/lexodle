import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'account.dart';
import 'app_log.dart';
import 'custom_game.dart';
import 'custom_mode.dart';
import 'custom_words.dart';
import 'daily.dart';
import 'equations.dart';
import 'game_header.dart' show gameTitleText;
import 'geography.dart';
import 'l10n/tr.dart';
import 'logic.dart' show Mark, luckText;
import 'main.dart';
import 'mode_filter.dart';
import 'mode_wheel.dart' show modeIconName;
import 'modes.dart';
import 'page_sheet.dart';
import 'players.dart';
import 'profile_sheet.dart';
import 'routes.dart';
import 'settings_popup.dart';
import 'share_link.dart' show colourOf;
import 'share_text.dart';
import 'sheet_language.dart';
import 'playstyle.dart' show Playstyle;
import 'stats.dart' show StyleNumbers;
import 'stay_anonymous.dart';
import 'stats_ui.dart' show GroupTable, TriesBars, showPlayerSheet;
import 'tonal.dart' show tonesOf;
import 'ui.dart';
import 'ui_kit.dart';
import 'versus_game.dart';
import 'words.dart';

/// The avatar of a player; a plain one for a player with no name on show.
class FaceAvatar extends StatelessWidget {
  const FaceAvatar(this.face, {super.key, this.size = 40});
  final PlayerFace face;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    if (face.id.isNotEmpty || face.you) {
      // (the edge tells the dark colour from the card it lies on)
      return DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: c.outlineVariant),
        ),
        child: ProfileAvatar(face.profile, size: size),
      );
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: c.outlineVariant, width: 1.5),
      ),
    );
  }
}

String faceName(PlayerFace f) => f.you
    ? tr.gameYou
    : f.named
    ? f.name
    : tr.playersAPlayer;

/// "ada, ben and cleo".
String faceNames(Iterable<PlayerFace> faces) {
  final names = [for (final f in faces) faceName(f)];
  return names.length < 2
      ? names.join()
      : tr.playersAnd(names.take(names.length - 1).join(', '), names.last);
}

/// What to say when the server did not do what was asked.
String askedText(Asked a) => switch (a) {
  Asked.offline => tr.playersOffline,
  Asked.tooMany => tr.playersTooMany,
  Asked.gone => tr.playersGone,
  Asked.over => tr.playersVersusOver,
  Asked.full => tr.playersFull,
  _ => tr.playersCannot,
};

Widget _wide(
  String text,
  VoidCallback? onTap, {
  bool filled = false,
  Key? key,
}) => filled
    ? FilledButton(key: key, onPressed: onTap, child: Text(text, maxLines: 1))
    : OutlinedButton(
        key: key,
        onPressed: onTap,
        child: Text(text, maxLines: 1),
      );

TextStyle _dim(BuildContext context, [double size = 13]) => TextStyle(
  fontSize: size,
  height: 1.5,
  color: Theme.of(context).colorScheme.onSurfaceVariant,
);

String _languageName(String code) {
  for (final l in WordBank.loadedLanguages ?? const <Language>[]) {
    if (l.code == code) return l.name.toLowerCase();
  }
  return code;
}

/// Sends [link] in the words of [text], by the phone's share menu.
Future<void> _shareLink(BuildContext context, String text) async {
  final messenger = ScaffoldMessenger.of(context);
  if (!await shareText(text)) showToastOn(messenger, tr.gameNoShareMenu);
}

/// Asks for a sign-in, when there is none: whether there is one now.
Future<bool> askSignIn(BuildContext context) async {
  if (players.signedIn) return true;
  await showSettingsPopup(
    context,
    (_) => SettingsPopup(
      title: tr.playersSignInTitle,
      child: const FlatCard(children: [_CloseSignedIn(child: AccountLine())]),
    ),
  );
  return players.signedIn;
}

/// Closes its popup once the player has signed in.
class _CloseSignedIn extends StatefulWidget {
  const _CloseSignedIn({required this.child});
  final Widget child;

  @override
  State<_CloseSignedIn> createState() => _CloseSignedInState();
}

class _CloseSignedInState extends State<_CloseSignedIn> {
  @override
  void initState() {
    super.initState();
    players.addListener(_look);
  }

  @override
  void dispose() {
    players.removeListener(_look);
    super.dispose();
  }

  bool _closed = false;

  void _look() {
    if (!players.signedIn || _closed) return;
    // (after a question over it has closed too)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _closed) return;
      if (ModalRoute.of(context)?.isCurrent ?? false) {
        _closed = true;
        Navigator.pop(context);
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Opens [page], or a sign-in first when it needs one.
Future<void> openWithOthers(BuildContext context, String route) async {
  if (!await askSignIn(context)) return;
  if (context.mounted) unawaited(Navigator.pushNamed(context, route));
}

/// A leaderboard: one language and one mode, over today, a week or a month.
class LeaderboardPage extends StatefulWidget {
  const LeaderboardPage({super.key});

  @override
  State<LeaderboardPage> createState() => _LeaderboardPageState();
}

class _LeaderboardPageState extends State<LeaderboardPage> {
  GameMode _mode = GameMode.classic;
  BoardSpan _span = BoardSpan.today;

  /// What is on show, by the choices that name it.
  (String, GameMode, BoardSpan)? _shown;
  PlayerBoard? _board;
  Asked? _asked;

  void _look(String lang) {
    final modes = GameMode.loopFor(lang);
    if (!modes.contains(_mode)) _mode = GameMode.classic;
    final now = (lang, _mode, _span);
    if (now == _shown) return;
    _shown = now;
    // (what was answered last shows at once; it is asked for again only when
    // it is old: see [Players.board])
    _board = players.boardKept(lang, _mode, _span);
    _asked = _board == null ? null : Asked.done;
    unawaited(_load(now));
  }

  Future<void> _load((String, GameMode, BoardSpan) what) async {
    if (players.id.isEmpty) await players.loadMe();
    final (lang, mode, span) = what;
    // (today's is given only to who finished it: not asked for before)
    if (span != BoardSpan.today ||
        players.finishedHere(lang, mode, dailyDate())) {
      unawaited(
        socialStats.loadGroup(lang, mode, dailyDate(), days: span.days),
      );
    }
    final (asked, board) = await players.board(lang, mode, span);
    if (!mounted || what != _shown) return;
    setState(() {
      _asked = asked;
      _board = board;
    });
  }

  /// The choice was used here: it stays until the page or the player closes it.
  var _choosing = false;

  void _closeChoice() {
    players.closeOnBoard();
    setState(() => _choosing = false);
    showToast(context, tr.playersChoiceWhere);
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return SheetLanguageScope(
      all: false,
      child: PageSheet(
        title: tr.playersLeaderboard,
        child: ListenableBuilder(
          listenable: Listenable.merge([players, sheetLanguage, socialStats]),
          builder: (context, _) {
            // (until the sheet has a language of its own, it is the app's)
            _look(sheetLanguage.language ?? appState.lang);
            final board = _board;
            final today = _span == BoardSpan.today;
            final words = _mode == GameMode.blitz;
            return ListView(
              padding: const EdgeInsets.fromLTRB(pageMargin, 0, pageMargin, 32),
              children: [
                ModeFilter(
                  showAll: false,
                  selected: _mode,
                  modes: GameMode.loopFor(_shown!.$1),
                  onSelect: (m) => setState(() => _mode = m!),
                ),
                const SizedBox(height: 12),
                TonalCard(
                  padding: const EdgeInsets.all(8),
                  child: SegmentTrack(
                    items: [
                      for (final (s, label) in [
                        (BoardSpan.today, tr.playersToday),
                        (BoardSpan.week, tr.playersDays(7)),
                        (BoardSpan.month, tr.playersDays(30)),
                      ])
                        (
                          label,
                          _span == s,
                          () => setState(() => _span = s),
                          ValueKey('span-${s.name}'),
                        ),
                    ],
                  ),
                ),
                if (players.id.isNotEmpty &&
                    (_choosing || players.asksOnBoard)) ...[
                  const SizedBox(height: 12),
                  TonalCard(
                    key: const ValueKey('board-name'),
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      children: [
                        StayAnonymous(
                          onTouch: () => _choosing = true,
                          onSaved: () {
                            if (_shown case final what?) unawaited(_load(what));
                          },
                        ),
                        _choiceFoot(context),
                      ],
                    ),
                  ),
                ],
                if (board == null) ...[
                  const SizedBox(height: 24),
                  Text(
                    _asked == null
                        ? tr.gameLoading
                        : today && _asked == Asked.refused
                        ? tr.playersBoardFinish
                        : askedText(_asked!),
                    key: const ValueKey('board-note'),
                    textAlign: TextAlign.center,
                    style: _dim(context, 14),
                  ),
                ] else ...[
                  ..._together(board, today: today, words: words),
                  SectionLabel(
                    today
                        ? tr.playersPlayedToday(board.of)
                        : tr.playersPlayedDays(board.of),
                  ),
                  GroupedList(
                    rows: [
                      for (final (i, r) in board.rows.indexed)
                        _row(c, i, r, today: today, words: words),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Caption(
                    today
                        ? (words
                              ? tr.playersBoardTodayWords
                              : tr.playersBoardToday)
                        : (words
                              ? tr.playersBoardDaysWords
                              : tr.playersBoardDays),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  /// Where the choice is when the leaderboard no longer shows it.
  Widget _choiceFoot(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(start: 16, end: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(tr.playersChoiceWhere, style: _dim(context, captionSize)),
        ),
        const SizedBox(width: 8),
        IconButton(
          key: const ValueKey('board-name-close'),
          tooltip: tr.homeDismiss,
          onPressed: _closeChoice,
          icon: const Icon(Icons.close, size: 20),
        ),
      ],
    ),
  );

  /// What everyone and the friends add up to, over the places.
  List<Widget> _together(
    PlayerBoard board, {
    required bool today,
    required bool words,
  }) {
    final (lang, mode, span) = _shown!;
    final stats = socialStats.group(lang, mode, dailyDate(), days: span.days);
    if (stats == null || stats.isEmpty) return const [];
    final tries = mode.unlimited || words ? 0 : dailyTriesOf(mode);
    final you = board.rows.where((r) => r.player.you).firstOrNull;
    return [
      const SizedBox(height: 12),
      TonalCard(
        key: const ValueKey('board-stats'),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Column(
          children: [
            if (stats.everyone case final all? when today && tries > 0)
              TriesBars(
                all,
                tries: tries,
                mine: you == null ? null : you.score ?? 0,
              ),
            GroupTable(
              stats,
              words: words,
              measures: mode.scored,
              risk: !mode.multi,
            ),
          ],
        ),
      ),
    ];
  }

  GroupRow _row(
    ColorScheme c,
    int i,
    BoardRow r, {
    required bool today,
    required bool words,
  }) {
    final f = r.player;
    final skill = r.skill, luck = r.luck;
    final numbers = [
      if (skill != null) (tr.gameSkillValue('${skill.round()}'), 'skill'),
      if (luck != null) (tr.gameLuckValue(luckText(luck)), 'luck'),
      if (skill != null) ('${tr.gameRisk} ${r.risk?.round() ?? '–'}', 'risk'),
    ];
    final limit = _mode.unlimited || words ? 0 : dailyTriesOf(_mode);
    return GroupRow(
      key: ValueKey('board-$i'),
      selected: f.you,
      chevron: false,
      onTap: () =>
          showPlayerSheet(context, f, r.style ?? StyleNumbers(mode: _mode)),
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 24,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${r.place}',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: f.you ? c.onSecondaryContainer : c.onSurfaceVariant,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          FaceAvatar(f, size: 36),
        ],
      ),
      title: Row(
        children: [
          Flexible(
            child: Text(
              faceName(f),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: f.named || f.you
                  ? null
                  : TextStyle(
                      color: c.onSurfaceVariant,
                      fontWeight: FontWeight.w400,
                    ),
            ),
          ),
          if (f.friend) ...[
            const SizedBox(width: 6),
            Icon(Icons.group, size: 16, color: c.primary),
          ],
        ],
      ),
      subtitle: today
          ? (numbers.isEmpty
                ? null
                : f.you
                // (the colours of the numbers do not read on the green)
                ? Text([for (final (t, _) in numbers) t].join(' · '))
                : Text.rich(
                    metricParts(c, [
                      for (final (i, n) in numbers.indexed) ...[
                        if (i > 0) (' · ', null),
                        n,
                      ],
                    ]),
                    maxLines: 1,
                  ))
          : r.mean == null
          ? null
          : Text(
              words
                  ? tr.playersMeanWords(r.mean!.toStringAsFixed(1))
                  : tr.playersMeanTries(r.mean!.toStringAsFixed(1)),
            ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (r.hinted && (f.friend || f.you)) ...[
            Icon(
              Icons.lightbulb,
              size: 16,
              color: c.onSurfaceVariant,
              semanticLabel: tr.gameHintWasUsed,
            ),
            const SizedBox(width: 6),
          ],
          Text(
            !today
                ? tr.playersOf('${r.solved}', '${_span.days}')
                : r.score == null
                ? (words ? '0' : '✕')
                : limit == 0
                ? '${r.score}'
                : '${r.score}/$limit',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: f.you
                  ? c.onSecondaryContainer
                  : r.score == null && today
                  ? c.error
                  : c.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

/// The search for a player, by name or by ID. [onFound] gets who was found, or
/// null when nothing is searched for.
class PlayerSearch extends StatefulWidget {
  const PlayerSearch({super.key, required this.onFound});
  final void Function(List<PlayerFace>? found) onFound;

  @override
  State<PlayerSearch> createState() => _PlayerSearchState();
}

class _PlayerSearchState extends State<PlayerSearch> {
  final _text = TextEditingController();
  Timer? _soon;

  @override
  void dispose() {
    _soon?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _typed(String text) {
    setState(() {});
    _soon?.cancel();
    final q = text.trim().replaceFirst('#', '');
    if (q.characters.length < 2) return widget.onFound(null);
    // (once the typing rests, not at every letter)
    _soon = Timer(const Duration(milliseconds: 350), () async {
      final (asked, found) = await players.find(q);
      if (!mounted || _text.text != text) return;
      if (asked == Asked.offline) showToast(context, tr.playersOffline);
      widget.onFound(found);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return TextField(
      key: const ValueKey('player-search'),
      controller: _text,
      onChanged: _typed,
      autocorrect: false,
      style: const TextStyle(fontSize: 14),
      decoration: InputDecoration(
        isDense: true,
        hintText: tr.playersSearch,
        prefixIcon: Icon(
          Icons.search,
          size: 20,
          color: c.onSurface.withValues(alpha: .6),
        ),
        suffixIcon: _text.text.isEmpty
            ? null
            : IconButton(
                key: const ValueKey('player-search-clear'),
                tooltip: tr.gameClose,
                icon: Icon(Icons.close, size: 20, color: c.onSurfaceVariant),
                onPressed: () {
                  _text.clear();
                  _typed('');
                },
              ),
        contentPadding: const EdgeInsets.symmetric(vertical: 15),
      ),
    );
  }
}

/// A player found: the name, and the ID that tells two of one name apart.
GroupRow foundRow(PlayerFace f, {Widget? trailing, VoidCallback? onTap}) =>
    GroupRow(
      key: ValueKey('found-${f.id}'),
      leading: FaceAvatar(f),
      title: Text(faceName(f), maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [shownId(f.id), if (f.friend) tr.playersIsFriend].join(' · '),
      ),
      trailing: trailing,
      chevron: false,
      onTap: onTap,
    );

/// The friends: your ID, who asks to be one, and how each one's day goes.
class FriendsPage extends StatefulWidget {
  const FriendsPage({super.key});

  @override
  State<FriendsPage> createState() => _FriendsPageState();
}

class _FriendsPageState extends State<FriendsPage> {
  List<PlayerFace>? _found;
  Asked? _asked;

  @override
  void initState() {
    super.initState();
    unawaited(() async {
      final asked = await players.loadFriends();
      if (!mounted) return;
      setState(() => _asked = asked);
      // (they are in view here, so the today tab need not say it)
      players.closeRequests();
    }());
  }

  /// Runs [what], and says so when it did not work.
  Future<void> _do(Future<Asked> what, {String? done}) async {
    final asked = await what;
    if (!mounted) return;
    // (the answer can bring another request into view)
    players.closeRequests();
    if (asked != Asked.done) {
      showToast(
        context,
        asked == Asked.gone ? tr.playersNoSuch : askedText(asked),
      );
    } else if (done != null) {
      showToast(context, done);
    }
  }

  Future<void> _add(PlayerFace f) async {
    await _do(players.askFriend(f.id));
    if (!mounted) return;
    final now = players.friends;
    final friend = now?.friends.any((x) => x.face.id == f.id) ?? false;
    if (friend || (now?.asked.any((x) => x.id == f.id) ?? false)) {
      showToast(context, friend ? tr.playersNowFriends : tr.playersAskedToast);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    Widget word(String text) => Text(
      text,
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: c.onSurface,
      ),
    );
    return PageSheet(
      title: tr.playersFriends,
      child: ListenableBuilder(
        listenable: players,
        builder: (context, _) {
          final all = players.friends;
          final asked = {for (final f in all?.asked ?? const []) f.id};
          final mine = {for (final f in all?.friends ?? const []) f.face.id};
          return ListView(
            padding: const EdgeInsets.fromLTRB(pageMargin, 0, pageMargin, 32),
            children: [
              PlayerSearch(onFound: (f) => setState(() => _found = f)),
              const SizedBox(height: 12),
              if (_found case final found?)
                if (found.isEmpty)
                  Text(
                    tr.playersNobody,
                    textAlign: TextAlign.center,
                    style: _dim(context, 14),
                  )
                else
                  GroupedList(
                    rows: [
                      for (final f in found)
                        foundRow(
                          f,
                          trailing: f.friend || mine.contains(f.id) || f.you
                              ? null
                              : word(
                                  asked.contains(f.id)
                                      ? tr.playersAsked
                                      : tr.playersAdd,
                                ),
                          onTap:
                              f.friend ||
                                  f.you ||
                                  mine.contains(f.id) ||
                                  asked.contains(f.id)
                              ? null
                              : () => _add(f),
                        ),
                    ],
                  )
              else ...[
                TonalCard(
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Caption(tr.playersYourId),
                            const SizedBox(height: 4),
                            SelectableText(
                              players.id.isEmpty ? '…' : shownId(players.id),
                              key: const ValueKey('friends-my-id'),
                              style: const TextStyle(
                                fontSize: 20,
                                letterSpacing: 1.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 160),
                        child: _wide(
                          tr.playersSendLink,
                          players.id.isEmpty
                              ? null
                              : () => _shareLink(
                                  context,
                                  tr.playersFriendText(players.friendLink),
                                ),
                          filled: true,
                          key: const ValueKey('friends-send-link'),
                        ),
                      ),
                    ],
                  ),
                ),
                if (all == null && _asked != null && _asked != Asked.done) ...[
                  const SizedBox(height: 16),
                  Text(askedText(_asked!), style: _dim(context)),
                ],
                if (all != null && all.friends.isEmpty) ...[
                  const SizedBox(height: 16),
                  Text(tr.playersFriendsIntro, style: _dim(context)),
                ],
                if (all != null && all.requests.isNotEmpty) ...[
                  SectionLabel(tr.playersWantsFriend),
                  GroupedList(
                    rows: [
                      for (final f in all.requests)
                        GroupRow(
                          key: ValueKey('request-${f.id}'),
                          leading: FaceAvatar(f),
                          title: Text(
                            faceName(f),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(shownId(f.id)),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                key: ValueKey('request-no-${f.id}'),
                                tooltip: tr.playersNo,
                                icon: const Icon(Icons.close),
                                onPressed: () =>
                                    _do(players.removeFriend(f.id)),
                              ),
                              IconButton.filled(
                                key: ValueKey('request-yes-${f.id}'),
                                tooltip: tr.playersAccept,
                                style: IconButton.styleFrom(
                                  backgroundColor: c.secondaryContainer,
                                  foregroundColor: c.onSecondaryContainer,
                                ),
                                icon: const Icon(Icons.check),
                                onPressed: () => _do(
                                  players.acceptFriend(f.id),
                                  done: tr.playersNowFriends,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
                if (all != null && all.friends.isNotEmpty) ...[
                  SectionLabel(tr.playersFriends),
                  GroupedList(
                    rows: [
                      for (final f in all.friends)
                        GroupRow(
                          key: ValueKey('friend-${f.face.id}'),
                          leading: FaceAvatar(f.face),
                          title: Text(
                            faceName(f.face),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            f.done == 0
                                ? tr.playersNotPlayed
                                : tr.playersDailiesToday(
                                    '${f.done}',
                                    '${max(f.of, f.done)}',
                                  ),
                          ),
                          trailing: f.streak == 0
                              ? null
                              : Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    TablerIcon(
                                      'flame',
                                      size: 18,
                                      color: c.secondary,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${f.streak}',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: c.onSurface,
                                      ),
                                    ),
                                  ],
                                ),
                          onTap: () => showFriendSheet(context, f, _do),
                        ),
                    ],
                  ),
                ],
                // (who was asked or blocked can be taken back)
                for (final (label, list, undo, key) in [
                  (
                    tr.playersWaitingAnswer,
                    all?.asked ?? const <PlayerFace>[],
                    tr.playersTakeBack,
                    'asked',
                  ),
                  (
                    tr.playersBlocked,
                    all?.blocked ?? const <PlayerFace>[],
                    tr.playersUnblock,
                    'blocked',
                  ),
                ])
                  if (list.isNotEmpty) ...[
                    SectionLabel(label),
                    GroupedList(
                      rows: [
                        for (final f in list)
                          GroupRow(
                            key: ValueKey('$key-${f.id}'),
                            leading: FaceAvatar(f),
                            title: Text(
                              faceName(f),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(shownId(f.id)),
                            trailing: word(undo),
                            chevron: false,
                            onTap: () => _do(players.removeFriend(f.id)),
                          ),
                      ],
                    ),
                  ],
              ],
            ],
          );
        },
      ),
    );
  }
}

/// A friend: your versus games, and the dailies of today, yours beside theirs.
Future<void> showFriendSheet(
  BuildContext context,
  Friend f,
  Future<void> Function(Future<Asked> what) run,
) => showAppSheet<void>(
  context,
  builder: (sheet) => _FriendSheet(
    f,
    onVersus: () {
      Navigator.pop(sheet);
      unawaited(showNewVersusSheet(context, with_: f.face));
    },
    onEnd: (what) {
      Navigator.pop(sheet);
      unawaited(run(what));
    },
  ),
);

class _FriendSheet extends StatefulWidget {
  const _FriendSheet(
    this.friend, {
    required this.onVersus,
    required this.onEnd,
  });
  final Friend friend;
  final VoidCallback onVersus;
  final void Function(Future<Asked> what) onEnd;

  @override
  State<_FriendSheet> createState() => _FriendSheetState();
}

class _FriendSheetState extends State<_FriendSheet> {
  final _lang = appState.lang;
  List<FriendDaily> _day = const [];

  @override
  void initState() {
    super.initState();
    unawaited(() async {
      final day = await players.friendDay(widget.friend.face.id, _lang);
      if (mounted && day != null) setState(() => _day = day);
    }());
    unawaited(socialStats.loadStylesOf(widget.friend.face.id, _lang));
  }

  String _score(GameMode mode, int? score) {
    if (score == null) return mode == GameMode.blitz ? '0' : '✕';
    return mode.limited ? '$score/${dailyTriesOf(mode)}' : '$score';
  }

  /// How your own daily of today went; null when it is not finished.
  String? _yours(GameMode mode) {
    final row = appState.history.dailyRow(dailyDate(), _lang, mode);
    if (row == null) return null;
    final n = mode == GameMode.blitz
        ? appState.history.blitzSolvedOn(dailyDate(), _lang)
        : appState.history.guessesOf(row.id).length;
    return _score(mode, row.won || mode == GameMode.blitz ? n : null);
  }

  /// The playstyle in the mode they play the most, which opens all of it.
  Widget _style(ColorScheme c) => ListenableBuilder(
    listenable: socialStats,
    builder: (context, _) {
      final f = widget.friend.face;
      final StyleNumbers? s = socialStats
          .stylesOf(f.id, _lang)
          ?.where((s) => s.style != null)
          .firstOrNull;
      final Playstyle? p = s?.style;
      if (s == null || p == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: GroupedList(
          rows: [
            GroupRow(
              key: const ValueKey('friend-style'),
              leading: TonalTile(
                p.icon,
                big: true,
                color: behaviourColor(c, p.early.label),
              ),
              title: Text(p.name),
              subtitle: Text(tr.homePlaystyleOf(s.mode.label)),
              onTap: () => showPlayerSheet(context, f, s),
            ),
          ],
        ),
      );
    },
  );

  Widget _daily(ColorScheme c, GameMode mode, FriendDaily? theirs) {
    final yours = _yours(mode);
    final seen = theirs != null && theirs.seen;
    return SizedBox(
      height: 40,
      child: Row(
        children: [
          TablerIcon(modeIconName(mode), size: 20, color: c.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(mode.label, maxLines: 1)),
          SizedBox(
            width: 52,
            child: Text(
              yours ?? '–',
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          SizedBox(
            width: 76,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (seen && theirs.hinted) ...[
                  Icon(
                    Icons.lightbulb,
                    size: 14,
                    color: c.onSurfaceVariant,
                    semanticLabel: tr.gameHintWasUsed,
                  ),
                  const SizedBox(width: 4),
                ],
                Flexible(
                  child: Text(
                    theirs == null
                        ? '–'
                        : seen
                        ? _score(mode, theirs.score)
                        : tr.playersDone,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: seen ? FontWeight.w700 : null,
                      color: seen ? null : c.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.friend;
    final name = faceName(f.face);
    final c = Theme.of(context).colorScheme;
    final dim = TextStyle(fontSize: 13, color: c.onSurfaceVariant);
    final done = {for (final d in _day) d.mode: d};
    final modes = [
      for (final m in GameMode.loopFor(_lang))
        if (done.containsKey(m) || _yours(m) != null) m,
    ];
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetHeader(
              title: Row(
                children: [
                  FaceAvatar(f.face),
                  const SizedBox(width: 12),
                  Flexible(child: Text(name, overflow: TextOverflow.ellipsis)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(pageMargin, 4, pageMargin, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _style(c),
                  TonalCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Caption(tr.playersVersus),
                        const SizedBox(height: 10),
                        StatsStrip([
                          ('${f.wins}', tr.playersYouWon, c.secondary),
                          ('${f.ties}', tr.playersTied, null),
                          ('${f.losses}', tr.playersWon(name), null),
                        ]),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  TonalCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Caption(
                                tr.playersTodayIn(_languageName(_lang)),
                              ),
                            ),
                            SizedBox(
                              width: 52,
                              child: Text(
                                tr.gameYou,
                                textAlign: TextAlign.right,
                                style: dim,
                              ),
                            ),
                            SizedBox(
                              width: 76,
                              child: Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.right,
                                style: dim,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        for (final m in modes) _daily(c, m, done[m]),
                        const SizedBox(height: 4),
                        Text(tr.playersFinishToSee, style: dim),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _wide(
                    tr.playersPlayVersus,
                    widget.onVersus,
                    filled: true,
                    key: const ValueKey('friend-versus'),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      for (final (key, label, colour, what) in [
                        (
                          'friend-remove',
                          tr.playersRemove,
                          c.onSurfaceVariant,
                          players.removeFriend,
                        ),
                        (
                          'friend-block',
                          tr.playersBlock,
                          c.error,
                          players.blockPlayer,
                        ),
                      ])
                        Expanded(
                          child: TextButton(
                            key: ValueKey(key),
                            onPressed: () => widget.onEnd(what(f.face.id)),
                            child: Text(label, style: TextStyle(color: colour)),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The versus games: those that wait for you, those that wait for others, and
/// those that are over.
class VersusPage extends StatefulWidget {
  const VersusPage({super.key});

  @override
  State<VersusPage> createState() => _VersusPageState();
}

class _VersusPageState extends State<VersusPage> {
  Asked? _asked;
  Timer? _again;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    // (a live one waits for nobody long: see it come while this is open)
    _again = Timer.periodic(const Duration(seconds: 20), (_) => _poll());
  }

  var _polls = 0;

  /// Looks again while this page is the one on show and the app is in front:
  /// every 20 seconds for 3 minutes, then every minute.
  void _poll() {
    _polls++;
    if (_polls > 9 && _polls % 3 != 0) return;
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null && state != AppLifecycleState.resumed) return;
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    unawaited(_load());
  }

  @override
  void dispose() {
    _again?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final asked = await players.loadVersus();
    if (mounted) setState(() => _asked = asked);
  }

  @override
  Widget build(BuildContext context) => PageSheet(
    title: tr.playersVersus,
    child: ListenableBuilder(
      listenable: players,
      builder: (context, _) {
        final all = players.versus;
        final open = [
          for (final v in all ?? const <Versus>[])
            if (!v.over) v,
        ];
        return ListView(
          padding: const EdgeInsets.fromLTRB(pageMargin, 0, pageMargin, 32),
          children: [
            _wide(
              tr.playersNewVersus,
              () => showNewVersusSheet(context),
              filled: true,
              key: const ValueKey('versus-new'),
            ),
            if (all == null && _asked != null && _asked != Asked.done) ...[
              const SizedBox(height: 16),
              Text(askedText(_asked!), style: _dim(context)),
            ],
            for (final (label, list) in [
              (tr.playersLiveWaiting, open.where((v) => v.yours && v.live)),
              (tr.playersYourTurn, open.where((v) => v.yours && !v.live)),
              (tr.playersWaitingThem, open.where((v) => !v.yours)),
              (
                tr.playersFinished,
                (all ?? const <Versus>[]).where((v) => v.over),
              ),
            ])
              if (list.isNotEmpty) ...[
                SectionLabel(label),
                GroupedList(rows: [for (final v in list) _row(context, v)]),
              ],
          ],
        );
      },
    ),
  );

  GroupRow _row(BuildContext context, Versus v) {
    final c = Theme.of(context).colorScheme;
    String score(VersusPlayer p) =>
        !p.done ? '…' : (p.score == null ? '✕' : '${v.shown(p.score!)}');
    final result = !v.over ? null : _result(c, v);
    final others = [for (final p in v.others) p.face];
    return GroupRow(
      key: ValueKey('versus-${v.id}'),
      leading: TonalTile(v.custom?.mode.icon ?? modeIconName(v.mode)),
      title: Text(
        others.isEmpty ? tr.playersNotHere : faceNames(others),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        (v.over
                ? [
                    if (v.live) tr.playersLive,
                    for (final p in v.players)
                      '${faceName(p.face)} ${score(p)}',
                  ]
                : [
                    v.label,
                    if (v.live)
                      tr.playersFiveMinutes
                    else ...[
                      if (!v.yours) '${tr.gameYou} ${score(v.players.first)}',
                      tr.playersDaysLeft(max(1, v.daysLeft(DateTime.now()))),
                    ],
                  ])
            .join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: result != null
          ? ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 120),
              child: Text(
                result.$1,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: result.$2,
                ),
              ),
            )
          : v.yours
          ? Text(
              v.live ? tr.playersJoin : tr.playersPlay,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: c.onSurface,
              ),
            )
          : null,
      // (one that ran out before you played it has nothing to open)
      onTap: v.over && !v.done
          ? null
          : () => Navigator.pushNamed(context, '${Routes.versus}?id=${v.id}'),
    );
  }

  static (String, Color)? _result(ColorScheme c, Versus v) {
    if (v.others.isEmpty) return null;
    final you = v.rank(v.players.first);
    final best = v.others.map(v.rank).reduce(min);
    if (you < best) return (tr.playersYouWon, c.secondary);
    if (you == best) return (tr.playersTied, c.onSurface);
    final winner = v.others.firstWhere((p) => v.rank(p) == best);
    return (tr.playersWon(faceName(winner.face)), c.onSurfaceVariant);
  }
}

/// How a versus stands now that you finished, in a line.
String versusLine(VersusGame game) {
  final v = game.versus;
  final you = v.players.first;
  if (game.live && !game.themOver && v.others.isNotEmpty) {
    return tr.playersOnRowNow(
      faceName(v.others.first.face),
      '${game.them.rows.length + 1}',
    );
  }
  if (!you.done || v.others.isEmpty) return '';
  final done = [
    for (final p in v.others)
      if (p.done || v.over) p,
  ];
  final wait = [
    for (final p in v.others)
      if (!p.done && !v.over) p.face,
  ];
  final parts = <String>[];
  if (done.isNotEmpty) {
    final best = done.map(v.rank).reduce(min);
    final first = [
      for (final p in done)
        if (v.rank(p) == best) p,
    ];
    final names = faceNames([for (final p in first) p.face]);
    // (a run counts words, which these lines do not)
    final score = v.run ? null : first.first.score;
    parts.add(
      v.rank(you) < best
          ? (score == null
                ? tr.playersBeat(names)
                : tr.playersBeatIn(names, '$score'))
          : v.rank(you) == best
          ? tr.playersTiedWith(names)
          : score == null
          ? tr.playersWon(names)
          : tr.playersWonIn(names, '$score'),
    );
  }
  if (wait.isNotEmpty) parts.add(tr.playersWaitingFor(faceNames(wait)));
  return parts.join(' ');
}

/// [versusLine] as it changes.
class VersusLine extends StatelessWidget {
  const VersusLine(this.game, {super.key});
  final VersusGame game;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: game,
    builder: (context, _) {
      final text = versusLine(game);
      return text.isEmpty
          ? const SizedBox.shrink()
          : Text(
              text,
              key: const ValueKey('versus-line'),
              style: const TextStyle(fontSize: 14, height: 1.4),
            );
    },
  );
}

/// Asks what to play and with whom, then starts it.
///
/// With [custom] it is of that mode, whose words are [words].
Future<void> showNewVersusSheet(
  BuildContext context, {
  PlayerFace? with_,
  CustomMode? custom,
  CustomWords? words,
}) => showAppSheet<void>(
  context,
  builder: (_) => _NewVersus(with_: with_, custom: custom, words: words),
);

class _NewVersus extends StatefulWidget {
  const _NewVersus({this.with_, this.custom, this.words});
  final PlayerFace? with_;
  final CustomMode? custom;
  final CustomWords? words;

  @override
  State<_NewVersus> createState() => _NewVersusState();
}

class _NewVersusState extends State<_NewVersus> {
  final _lang = appState.lang;
  GameMode _mode = GameMode.classic;
  late final _picked = {if (widget.with_ case final f?) f.id: f};
  bool _live = false, _busy = false;
  List<PlayerFace>? _found;

  @override
  void initState() {
    super.initState();
    if (players.friends == null) unawaited(players.loadFriends());
  }

  void _pick(PlayerFace f) => setState(() {
    if (_picked.remove(f.id) != null) return;
    // (a live versus is between two)
    if (_live) _picked.clear();
    if (_picked.length < 9) _picked[f.id] = f;
  });

  /// Leaves for the custom modes, keeping the player this versus was to be
  /// with.
  void _toCustom() {
    try {
      final navigator = Navigator.of(context);
      navigator.pop();
      unawaited(
        navigator.pushNamed(Routes.customModes, arguments: widget.with_),
      );
    } catch (e) {
      appLog.w('versus', 'could not open the custom modes: ${e.runtimeType}');
    }
  }

  void _kind({required bool live}) => setState(() {
    _live = live;
    if (live && _picked.length > 1) _picked.clear();
    if (!versusMode(_mode, live: live)) _mode = GameMode.classic;
  });

  /// Draws the words, starts it on the server, and goes to it; with [link] the
  /// phone's share menu comes first.
  Future<void> _start({bool link = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final language = (await WordBank.languages()).firstWhere(
        (l) => l.code == _lang,
      );
      final custom = widget.custom;
      final puzzle = custom != null
          ? CustomPuzzle.draw(custom, widget.words!, Random.secure())?.text
          : VersusPuzzle.draw(
              await versusBank(language, _mode),
              _mode,
              Random.secure(),
            )?.text;
      if (puzzle == null) {
        showToastOn(messenger, tr.homeCouldNotLoadWords);
        return;
      }
      final (asked, v) = await players.newVersus(
        lang: _lang,
        mode: custom != null ? Versus.customName : _mode.name,
        puzzle: puzzle,
        with_: [..._picked.keys],
        live: _live,
      );
      if (v == null) {
        showToastOn(
          messenger,
          asked == Asked.gone ? tr.playersNoSuch : askedText(asked),
        );
        return;
      }
      if (link) await sendVersusLink(messenger, v);
      if (!navigator.mounted) return;
      navigator.pop();
      unawaited(navigator.pushNamed('${Routes.versus}?id=${v.id}'));
    } catch (e) {
      appLog.w('versus', 'could not start one: ${e.runtimeType}');
      showToastOn(messenger, tr.playersCannot);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final custom = widget.custom;
    final (:length, :tries) = custom != null
        ? (length: custom.length, tries: custom.tries)
        : versusShape(_mode);
    return SheetFrame(
      title: tr.playersNewVersus,
      child: ListenableBuilder(
        listenable: players,
        builder: (context, _) {
          final friends = [
            for (final f in players.friends?.friends ?? const <Friend>[])
              f.face,
          ];
          final shown =
              _found ??
              [
                ...friends,
                // (one found by a search stays in view)
                for (final p in _picked.values)
                  if (!friends.any((f) => f.id == p.id)) p,
              ];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentTrack(
                dimmed: {if (custom?.run ?? false) 1},
                items: [
                  (
                    tr.playersDays(7),
                    !_live,
                    () => _kind(live: false),
                    const ValueKey('versus-days'),
                  ),
                  (
                    tr.playersLiveTab,
                    _live,
                    () => custom?.run ?? false
                        ? showToast(context, tr.customRunNotLive)
                        : _kind(live: true),
                    const ValueKey('versus-live'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                _live ? tr.playersLiveIntro : tr.playersVersusIntro,
                style: _dim(context),
              ),
              const SizedBox(height: 12),
              if (custom != null)
                GroupedList(
                  rows: [
                    GroupRow(
                      key: const ValueKey('versus-custom'),
                      leading: TonalTile(custom.icon),
                      title: Text(custom.name),
                      subtitle: Text(tr.customVersusFixed),
                    ),
                  ],
                )
              else
                ModeFilter(
                  showAll: false,
                  selected: _mode,
                  modes: [
                    for (final m in GameMode.loopFor(_lang))
                      if (versusMode(m, live: _live)) m,
                  ],
                  onSelect: (m) => setState(() => _mode = m!),
                ),
              // (a mode you make yourself is put together on its own page,
              // which sends the versus from there)
              if (custom == null && appState.stepOpen('mode settings')) ...[
                const SizedBox(height: 8),
                GroupedList(
                  rows: [
                    GroupRow(
                      key: const ValueKey('versus-to-custom'),
                      leading: const TonalTile('adjustments-horizontal'),
                      title: Text(tr.customTitle),
                      subtitle: Text(tr.customRowSub),
                      onTap: _toCustom,
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              Text(
                '${tr.playersWordsIn(custom?.boards ?? _mode.boards, _languageName(_lang))} · '
                '${gameTitleText(date: '', length: length, tries: tries, endless: custom?.unlimited ?? _mode.unlimited, tiles: _mode == GameMode.equations)}',
                textAlign: TextAlign.center,
                style: _dim(context),
              ),
              const SizedBox(height: 14),
              PlayerSearch(onFound: (f) => setState(() => _found = f)),
              const SizedBox(height: 10),
              if (_found != null && shown.isEmpty)
                Text(
                  tr.playersNobody,
                  textAlign: TextAlign.center,
                  style: _dim(context),
                )
              else
                GroupedList(
                  rows: [
                    for (final f in shown)
                      if (!f.you)
                        foundRow(
                          f,
                          trailing: TickBox(_picked.containsKey(f.id)),
                          onTap: () => _pick(f),
                        ),
                  ],
                ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _wide(
                      tr.playersSendALink,
                      _busy ? null : () => _start(link: true),
                      key: const ValueKey('versus-send-link'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _wide(
                      tr.playersPlay,
                      _busy || _picked.isEmpty ? null : _start,
                      filled: true,
                      key: const ValueKey('versus-play'),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The words a versus of [mode] is played with.
Future<WordBank> versusBank(Language language, GameMode mode) =>
    mode == GameMode.themed
    ? Geography.load(language)
    : mode == GameMode.equations
    ? Equations.load(language)
    : WordBank.load(language);

/// Sends the link to [v] by the phone's share menu.
Future<void> sendVersusLink(ScaffoldMessengerState messenger, Versus v) async {
  final link = Players.versusLink(v.id);
  final ok = await shareText(
    v.live ? tr.playersLiveText(link) : tr.playersVersusText(link),
  );
  if (!ok) showToastOn(messenger, tr.gameNoShareMenu);
}

/// Before a live versus: it starts when both are here.
class LiveLobby extends StatelessWidget {
  const LiveLobby(this.game, {super.key});
  final VersusGame game;

  @override
  Widget build(BuildContext context) => PageSheet(
    title: tr.playersLiveVersus,
    child: ListenableBuilder(
      listenable: game,
      builder: (context, _) {
        final c = Theme.of(context).colorScheme;
        final dim = _dim(context, 14);
        final v = game.versus;
        final them = v.others.firstOrNull?.face;
        final count = game.countdown;
        final (:length, :tries) = versusShapeOf(v);
        Widget side(PlayerFace? f, bool here) => Expanded(
          child: Column(
            children: [
              Opacity(
                opacity: here ? 1 : .4,
                child: FaceAvatar(f ?? const PlayerFace(), size: 72),
              ),
              const SizedBox(height: 10),
              Text(
                f == null ? '…' : faceName(f),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(here ? tr.playersHere : tr.playersNotHere, style: dim),
            ],
          ),
        );
        return ListView(
          padding: const EdgeInsets.fromLTRB(pageMargin, 24, pageMargin, 32),
          children: [
            Row(
              children: [
                side(v.players.first.face, true),
                SizedBox(
                  width: 72,
                  child: count == null
                      ? Center(
                          child: TablerIcon(
                            'swords',
                            size: 32,
                            color: c.primary,
                          ),
                        )
                      : Text(
                          '$count',
                          key: const ValueKey('live-count'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 56,
                            fontWeight: FontWeight.w700,
                            color: c.primary,
                          ),
                        ),
                ),
                side(them, game.them.here || count != null),
              ],
            ),
            const SizedBox(height: 32),
            Text(
              '${tr.playersModeIn(v.label, _languageName(v.lang))} · '
              '${gameTitleText(date: '', length: length, tries: tries, endless: tries == 0, tiles: v.mode == GameMode.equations)} · '
              '${tr.playersFiveMinutes}',
              textAlign: TextAlign.center,
              style: dim,
            ),
            const SizedBox(height: 32),
            if (game.elsewhere || (game.offline && count == null)) ...[
              Text(
                game.elsewhere ? tr.playersElsewhere : tr.playersOffline,
                textAlign: TextAlign.center,
                style: dim.copyWith(color: c.error),
              ),
              const SizedBox(height: 16),
            ],
            if (count == null) ...[
              Text(
                them == null
                    ? tr.playersLobbyAnyone
                    : tr.playersLobbyCall(faceName(them)),
                textAlign: TextAlign.center,
                style: dim,
              ),
              const SizedBox(height: 16),
              _wide(
                tr.playersSendALink,
                () => sendVersusLink(ScaffoldMessenger.of(context), v),
                filled: true,
                key: const ValueKey('live-send-link'),
              ),
              const SizedBox(height: 4),
              TextButton(
                key: const ValueKey('live-cancel'),
                onPressed: () {
                  unawaited(players.leaveVersus(v.id));
                  Navigator.pop(context);
                },
                child: Text(
                  tr.playersCancel,
                  style: TextStyle(color: c.onSurfaceVariant),
                ),
              ),
            ] else
              Text(
                tr.playersClockRuns,
                textAlign: TextAlign.center,
                style: dim,
              ),
          ],
        );
      },
    ),
  );
}

/// Under the bar of a live versus: how the other one stands, and their board in
/// colours alone.
class LiveStrip extends StatelessWidget implements PreferredSizeWidget {
  const LiveStrip(this.game, {super.key});
  final VersusGame game;

  @override
  Size get preferredSize => const Size.fromHeight(92);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: game,
    builder: (context, _) {
      final c = Theme.of(context).colorScheme;
      final v = game.versus;
      final them = game.them;
      final face = v.others.firstOrNull?.face ?? const PlayerFace();
      final (:length, tries: most) = versusShapeOf(v);
      final boards = v.mode.boards;
      final rows = [for (final r in them.rows) r.split('|')];
      final n = rows.length;
      // (with no limit of tries, the last rows are on show)
      final tries = most > 0 ? most : 8;
      final from = most > 0 ? 0 : max(0, n + 1 - tries);
      Color? fill(int board, int at, int i) {
        final row = at + from;
        if (row < n) {
          final r = rows[row];
          if (board >= r.length || i >= r[board].length) return null;
          return switch (colourOf(r[board][i])) {
            null => null,
            Mark.absent => tonesOf(context).s3,
            final m => markColors(c, m).$1,
          };
        }
        return row == n && i < them.typed && !them.done
            ? c.onSurfaceVariant
            : null;
      }

      // as large as the height allows, and four boards in a third of the width
      final size = min(
        12.0,
        min(
          (84 - 2 * (tries - 1)) / tries,
          112 / (boards * length) - (boards > 1 ? 1.4 : 2),
        ),
      );
      final gap = size < 8 ? 1.0 : 2.0;
      final solved = v.others.firstOrNull?.game?.numbers.solved;
      final text = game.offline
          ? tr.playersOfflineClock
          : game.elsewhere
          ? tr.playersElsewhere
          : them.done
          ? (solved == false ? tr.gameNotSolved : tr.playersDoneIn('$n'))
          : most == 0
          ? tr.gameGuessCount(n)
          : tr.playersOnRow('${min(n + 1, tries)}', '$tries');
      return SizedBox(
        height: 92,
        child: Semantics(
          container: true,
          label: '${faceName(face)}, $text',
          excludeSemantics: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(54, 2, 54, 6),
            child: Row(
              children: [
                FaceAvatar(face),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        faceName(face),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        text,
                        key: const ValueKey('live-state'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.35,
                          color: game.offline || game.elsewhere
                              ? c.error
                              : c.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Opacity(
                  opacity: game.offline ? .4 : 1,
                  child: Row(
                    spacing: 4,
                    children: [
                      for (var b = 0; b < boards; b++)
                        Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          spacing: gap,
                          children: [
                            for (var row = 0; row < tries; row++)
                              Row(
                                spacing: gap,
                                children: [
                                  for (var i = 0; i < length; i++)
                                    Container(
                                      width: size,
                                      height: size,
                                      decoration: BoxDecoration(
                                        color: fill(b, row, i),
                                        borderRadius: BorderRadius.circular(
                                          size / 4,
                                        ),
                                        border: fill(b, row, i) == null
                                            ? Border.all(
                                                color: c.outlineVariant,
                                              )
                                            : null,
                                      ),
                                    ),
                                ],
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// In place of "how you compare" at the end of a daily, for a player who is
/// not signed in.
class SignInToCompare extends StatelessWidget {
  const SignInToCompare({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(Icons.public, size: 18, color: c.onSurfaceVariant),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            tr.playersSeeOthers,
            style: const TextStyle(fontSize: 13),
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton(
          key: const ValueKey('compare-sign-in'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 36),
            padding: const EdgeInsets.symmetric(horizontal: 14),
          ),
          onPressed: () => askSignIn(context),
          child: Text(tr.playersSignIn),
        ),
      ],
    );
  }
}
