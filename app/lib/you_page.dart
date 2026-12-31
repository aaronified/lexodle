import 'package:flutter/material.dart';

import 'account.dart' show AccountLine;
import 'achievements_page.dart' show achievementCount;
import 'app_log.dart';
import 'language_picker.dart' show LanguageBar;
import 'language_sheet.dart';
import 'ladder.dart' show learnTabOpen;
import 'learn_home.dart' show howToPlayRow;
import 'lex_widgets.dart' show LexChip;
import 'main.dart';
import 'medal.dart';
import 'daily.dart' show dailyDate;
import 'players_ui.dart' show openWithOthers;
import 'modes.dart' show GameMode;
import 'mode_settings_page.dart' show knownModes;
import 'profile_sheet.dart';
import 'routes.dart';
import 'share_link.dart' show dailyGameKey;
import 'store.dart' show achievements;
import 'tonal.dart';
import 'streak_week.dart';
import 'ui_kit.dart';
import 'ui.dart';
import 'words.dart';
import 'l10n/tr.dart';

/// The fourth tab: the player chip and the settings cog, the week's streak, and
/// the doors to the achievements, history, the modes, the solver, diy, the
/// language and the other players, in four groups, then how to play classic until the
/// learn tab shows. A new player sees a door once enough games are played.
class YouPage extends StatefulWidget {
  const YouPage({super.key});

  @override
  State<YouPage> createState() => _YouPageState();
}

class _YouPageState extends State<YouPage> {
  @override
  void initState() {
    super.initState();
    _loadLangs();
  }

  Future<void> _loadLangs() async {
    try {
      // read once, so the flags of the languages are known: draw them again
      await WordBank.languages();
      if (mounted) setState(() {});
    } catch (e) {
      appLog.w('you', 'languages failed ${e.runtimeType}');
    }
  }

  /// The sheet where the languages of the switchers are ticked.
  void _pickLanguages() => showLanguagesChooser(context);

  /// The medals earned in this language: "7 bronze · 2 silver · 1 gold".
  String _medals() {
    final n = {for (final m in Medal.values) m: 0};
    for (final a in achievements) {
      final t = (appState.ach[a.id]?.times ?? 0).clamp(0, a.count);
      for (var i = 0; i < t; i++) {
        final m = a.levels[i].medal;
        n[m] = n[m]! + 1;
      }
    }
    String said(Medal m, int k) => switch (m) {
      Medal.bronze => tr.homeBronze(k),
      Medal.silver => tr.homeSilver(k),
      Medal.gold => tr.homeGold(k),
      Medal.platinum => tr.homePlatinum(k),
    };
    return [
      for (final m in Medal.values)
        if (n[m]! > 0) said(m, n[m]!),
    ].join(' · ');
  }

  /// The last game, in a line: how it went and when (see [lastGameLine]).
  String? _lastGame() {
    try {
      final h = appState.history;
      if (h.games.isEmpty) return null;
      final g = h.games.last;
      return lastGameLine(
        at: g.at,
        won: g.won,
        used: h.guessesOf(g.id).length,
        tries: g.tries,
        // (liar and blitz keep no limit to show either)
        endless: !g.mode.scored || (g.mode.endless && g.daily.isEmpty),
        now: DateTime.now(),
      );
    } catch (e) {
      appLog.w('you', 'last game failed ${e.runtimeType}');
      return null;
    }
  }

  /// "113 games · since 2026-09-02", or nothing before the first game.
  String? _since() {
    try {
      final h = appState.history;
      if (h.games.isEmpty) return null;
      final d = DateTime.fromMillisecondsSinceEpoch(h.games.first.at);
      String two(int v) => v.toString().padLeft(2, '0');
      return tr.homeSince(
        h.games.length,
        '${d.year}-${two(d.month)}-${two(d.day)}',
      );
    } catch (e) {
      appLog.w('you', 'since failed ${e.runtimeType}');
      return null;
    }
  }

  void _push(BuildContext context, String route, {Object? arguments}) {
    try {
      Navigator.pushNamed(context, route, arguments: arguments);
    } catch (e) {
      appLog.w('you', 'open failed ${e.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([appState, players]),
      builder: (context, _) {
        final style = appState.style;
        final progress = <GroupRow>[
          if (appState.stepOpen('achievements'))
            _row(
              'achievements',
              tr.homeAchievements,
              '${tr.homeEarnedOf(appState.unlockedCount, achievementCount())}'
                  '${_medals().isEmpty ? '' : ' · ${_medals()}'}',
              icon: 'trophy',
              trailingWidget: appState.lexUnlocked
                  ? LexChip(appState.lexBalance)
                  : null,
              onTap: () => _push(context, Routes.achievements),
            ),
          if (appState.stepOpen('your numbers'))
            _row(
              'history',
              tr.homeHistory,
              _lastGame() ?? tr.homeEveryGame,
              icon: 'hourglass',
              onTap: () => _push(context, Routes.history),
            ),
          if (appState.stepOpen('your numbers') && style != null)
            _row(
              'playstyle',
              tr.homePlaystyle,
              style.name,
              icon: style.icon,
              onTap: () => _push(context, Routes.playstyle),
            ),
        ];
        final play = <GroupRow>[
          if (appState.stepOpen('mode settings') && knownModes().isNotEmpty)
            _row(
              'modeset',
              tr.homeModeSettings,
              tr.homeForFreePlay,
              icon: 'settings',
              onTap: () => _push(context, Routes.modeSettings),
            ),
          if (appState.stepOpen('mode settings'))
            _row(
              'custom',
              tr.customTitle,
              tr.customRowSub,
              icon: 'adjustments-horizontal',
              onTap: () => _push(context, Routes.customModes),
            ),
          if (appState.stepOpen('solver'))
            _row(
              'solver',
              tr.homeSolver,
              tr.homeSolverSub,
              icon: 'calculator',
              onTap: () => _push(context, Routes.solver),
            ),
          if (appState.stepOpen('diy'))
            _row(
              'diy',
              tr.homeDiy,
              tr.homeDiySub,
              icon: 'puzzle',
              onTap: () => _push(context, Routes.diy),
            ),
        ];
        final you = <GroupRow>[
          if (appState.stepOpen('language'))
            _row(
              'language',
              tr.homeLanguages,
              null,
              subtitle: Row(
                children: [
                  for (final c in appState.playLangs) ...[
                    languageBadge(c, size: 14),
                    const SizedBox(width: 6),
                  ],
                  Text(tr.homeTicked(appState.playLangs.length)),
                ],
              ),
              icon: 'world',
              onTap: _pickLanguages,
            ),
        ];
        final waiting =
            players.versus?.where((v) => v.yours && !v.over).length ?? 0;
        final lang = appState.lang;
        final standing = players.standing(
          dailyGameKey(lang, GameMode.classic, dailyDate()),
        );
        final friends = players.friends;
        final others = <GroupRow>[
          if (appState.stepOpen('friends')) ...[
            _row(
              'versus',
              tr.playersVersus,
              waiting == 0 ? tr.playersVersusLine : tr.playersWaiting(waiting),
              icon: 'swords',
              onTap: () => openWithOthers(context, Routes.versus),
            ),
            _row(
              'leaderboard',
              tr.playersLeaderboard,
              standing == null
                  ? tr.playersBoardLine
                  : tr.playersBoardPlace(
                      GameMode.classic.label,
                      '${standing.place}',
                      '${standing.of}',
                    ),
              icon: 'laurel-wreath',
              onTap: () => openWithOthers(context, Routes.leaderboard),
            ),
            _row(
              'friends',
              tr.homeFriends,
              friends == null ||
                      (friends.friends.isEmpty && friends.requests.isEmpty)
                  ? tr.playersFriendsLine
                  : [
                      tr.playersFriendCount(friends.friends.length),
                      if (friends.requests.isNotEmpty)
                        tr.playersRequestCount(friends.requests.length),
                    ].join(' · '),
              icon: 'bubble-text',
              onTap: () => openWithOthers(context, Routes.friends),
            ),
          ],
        ];
        // how to play classic, until a second mode opens the learn tab
        final learn = <GroupRow>[
          if (appState.stepOpen('how to play') && !learnTabOpen(appState.level))
            howToPlayRow(
              context,
              GameMode.classic,
              key: const ValueKey('you-row-how-to-play'),
            ),
        ];
        return SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              // the language slider is the top bar; the player chip, which was
              // the header, is the first row of the page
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
                    _hero(context),
                    const SizedBox(height: 12),
                    const StreakWeek(),
                    if (others.isNotEmpty) ...[
                      SectionLabel(tr.playersWithOthers),
                      GroupedList(rows: others),
                    ],
                    if (progress.isNotEmpty) ...[
                      SectionLabel(tr.homeYourRecord),
                      GroupedList(rows: progress),
                    ],
                    if (play.isNotEmpty) ...[
                      SectionLabel(tr.homeSectionPlay),
                      GroupedList(rows: play),
                    ],
                    if (you.isNotEmpty) ...[
                      SectionLabel(tr.homeSectionYou),
                      GroupedList(rows: you),
                    ],
                    if (learn.isNotEmpty) ...[
                      SectionLabel(tr.homeSectionLearn),
                      GroupedList(rows: learn),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// The player, the hero of the page: a large avatar, the name, and how many
  /// games since when. Tapping it opens the profile sheet.
  Widget _hero(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final since = _since();
    // the player has a card of its own
    return Material(
      color: tonesOf(context).s1,
      borderRadius: BorderRadius.circular(radiusContainer),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [_player(context, c, since), const AccountLine()],
      ),
    );
  }

  Widget _player(BuildContext context, ColorScheme c, String? since) {
    return InkWell(
      key: const ValueKey('you-chip'),
      onTap: () => showProfileSheet(context),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            ProfileAvatar(appState.profile, size: 64),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    // the name nobody changed, in the app's language
                    appState.profile.name == 'player'
                        ? tr.restPlayer
                        : appState.profile.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (since != null)
                    Text(
                      since,
                      key: const ValueKey('you-since'),
                      style: TextStyle(fontSize: 13, color: c.onSurfaceVariant),
                    ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 22, color: c.onSurfaceVariant),
          ],
        ),
      ),
    );
  }

  GroupRow _row(
    String id,
    String title,
    String? sub, {
    required VoidCallback onTap,
    required String icon,
    Widget? trailingWidget,
    Widget? subtitle,
  }) {
    return GroupRow(
      key: ValueKey('you-row-$id'),
      leading: TonalTile(icon),
      title: Text(title),
      subtitle: subtitle ?? (sub == null ? null : Text(sub)),
      trailing: trailingWidget,
      onTap: onTap,
    );
  }
}

/// The last game in a line, "last: solved in 4/6 · today": how it went, and
/// the local day it ended ([at], in ms since the epoch, UTC) told against
/// [now]. Yesterday is the calendar day before, not 24 hours before, so a
/// change of the clocks does not skip it. A free play mastermind ([endless])
/// has no tries to count against: "solved in 7".
String lastGameLine({
  required int at,
  required bool won,
  required int used,
  required int tries,
  required bool endless,
  required DateTime now,
}) {
  final day = DateTime.fromMillisecondsSinceEpoch(at);
  final yesterday = DateTime(now.year, now.month, now.day - 1);
  String two(int v) => v.toString().padLeft(2, '0');
  final date = DateUtils.isSameDay(day, now)
      ? tr.homeToday
      : DateUtils.isSameDay(day, yesterday)
      ? tr.homeYesterday
      : '${day.year}-${two(day.month)}-${two(day.day)}';
  final how = !won
      ? tr.homeMissed
      : endless
      ? tr.gameSolvedIn(used)
      : tr.homeSolvedSlash(used, tries);
  return tr.homeLastGame(how, date);
}
