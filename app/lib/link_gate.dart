import 'package:flutter/material.dart';

import 'app_log.dart';
import 'app_shell.dart' show HomeSwitch;
import 'daily.dart';
import 'main.dart';
import 'modes.dart';
import 'multi_review.dart';
import 'open_review.dart';
import 'profile_sheet.dart' show profileBg, profileFg;
import 'puzzle.dart';
import 'review.dart';
import 'routes.dart';
import 'share_link.dart';
import 'ui.dart';
import 'words.dart';

/// Opening a shared link (#284). A game is played and counted once on a
/// phone: a link to a game already played here opens that game as it ended,
/// from the history, and starts nothing. The first time, it is played: today's
/// daily as the receiver's own daily, scored; a daily of an earlier day as an
/// ordinary free game, scored (statistics, achievements and lex) but not that
/// day's daily (no streak, no daily record); any other game, drawn at random or
/// made by someone, as an ordinary free game too. A puzzle made on this phone,
/// and a link that shows someone's own guesses, are not scored. The sender is
/// kept with the game, and shown on its page.

/// Keeps [sender] (when the link named one) as a sender of the game [key].
void keepSender(String key, LinkSender? sender) {
  if (sender == null) return;
  try {
    appState.addLinkSender(key, sender);
  } catch (e) {
    appLog.w('share', 'could not keep a sender: ${e.runtimeType}');
  }
}

/// The game of [lang] already played on this phone that a link to these
/// words names, as its review page; null when it was not played here.
Widget? playedBeforePage(
  WordBank bank, {
  required GameMode mode,
  required int length,
  required int tries,
  required List<String> answers,
}) {
  try {
    final g = playedGameOf(
      appState.history,
      lang: bank.language.code,
      mode: mode,
      length: length,
      tries: tries,
      answers: answers,
    );
    if (g == null || appState.history.guessesOf(g.id).isEmpty) return null;
    return reviewPageOf(reviewRecordOf(bank, appState.history, g));
  } catch (e) {
    appLog.w('share', 'could not open a game played: ${e.runtimeType}');
    return null;
  }
}

/// The page a link to a game that is not a daily opens: the game as it ended
/// when it was played here, or else what [play] makes. [play] is given the
/// identity the game is kept and counted under, or null for a game that is not
/// scored: a puzzle made here, or one opened with guesses in it ([shown]).
Widget linkGamePage(
  WordBank bank, {
  required GameMode mode,
  required int length,
  required int tries,
  required List<String> answers,
  bool shown = false,
  required Widget Function(String? linkKey) play,
}) {
  final key = wordsGameKey(
    bank.language.code,
    mode,
    length: length,
    tries: tries,
    answers: answers,
  );
  final before =
      _countedPage(bank, key) ??
      playedBeforePage(
        bank,
        mode: mode,
        length: length,
        tries: tries,
        answers: answers,
      );
  if (before != null) {
    // (what was left of it, when it was played another way since)
    appState.clearProgress('f|$key');
    return PlayedBefore(child: before);
  }
  if (shown || appState.linkGames.made.contains(key)) return play(null);
  // a game played here that has no guess to show (its time ran out) is over too
  if (!appState.linkGames.counted.containsKey(key) &&
      playedGameOf(
            appState.history,
            lang: bank.language.code,
            mode: mode,
            length: length,
            tries: tries,
            answers: answers,
          ) !=
          null) {
    appState.countLinkGame(key, null);
  }
  final page = play(key);
  return appState.linkGames.counted.containsKey(key)
      ? PlayedBefore(child: page)
      : page;
}

/// The review of the shared game [key] that counted here, from the row kept
/// with it (a mastermind settles on its own word, so its words do not find it);
/// null when it did not count, or its row is gone.
Widget? _countedPage(WordBank bank, String key) {
  try {
    final id = appState.linkGames.counted[key];
    final g = id == null ? null : appState.history.byId(id);
    if (g == null || appState.history.guessesOf(g.id).isEmpty) return null;
    return reviewPageOf(reviewRecordOf(bank, appState.history, g));
  } catch (e) {
    appLog.w('share', 'could not open a game counted: ${e.runtimeType}');
    return null;
  }
}

/// The review page of a record [reviewRecordOf] made.
Widget reviewPageOf(Object record) => record is MultiRecord
    ? MultiReviewPage(record: record)
    : ReviewPage(record: record as GameRecord);

/// Tells the player, once the page is up, that the link was played before.
class PlayedBefore extends StatefulWidget {
  const PlayedBefore({super.key, required this.child});
  final Widget child;

  @override
  State<PlayedBefore> createState() => _PlayedBeforeState();
}

class _PlayedBeforeState extends State<PlayedBefore> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        if (mounted) {
          showToast(
            context,
            'played on this phone already: here is how it went',
          );
        }
      } catch (e) {
        appLog.w('share', 'could not say it was played: ${e.runtimeType}');
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The day a link to the daily of [date] opens, for a player of [lang]: the
/// day as it ended when it was played here, today's daily itself, or an
/// earlier day as an ordinary scored game. Null for a day still to come (the link is not
/// played).
DailyDay? dailyLinkDay(
  String lang,
  GameMode mode,
  String date, {
  String? today,
}) {
  final now = today ?? dailyDate();
  if (date.compareTo(now) > 0) return null;
  final kept = keptDailyDay(lang, mode, date);
  if (kept != null) return kept;
  return date == now ? DailyDay(mode, date) : DailyDay(mode, date, past: true);
}

/// Says once, after the first frame, that a link could not be opened, and
/// shows [child] (the page the app falls back to) in its place.
class LinkNote extends StatefulWidget {
  const LinkNote({super.key, required this.text, required this.child});
  final String text;
  final Widget child;

  @override
  State<LinkNote> createState() => _LinkNoteState();
}

class _LinkNoteState extends State<LinkNote> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        showToast(context, widget.text);
      } catch (e) {
        appLog.w(
          'link',
          'could not say a link was not opened: ${e.runtimeType}',
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Opens a link to a daily: loads the link's language, then the day
/// [dailyLinkDay] names.
class DailyLinkGate extends StatefulWidget {
  const DailyLinkGate({super.key, required this.puzzle, this.sender});
  final Puzzle puzzle;
  final LinkSender? sender;

  @override
  State<DailyLinkGate> createState() => _DailyLinkGateState();
}

class _DailyLinkGateState extends State<DailyLinkGate> {
  DailyDay? _day;
  bool? _played;

  @override
  void initState() {
    super.initState();
    final p = widget.puzzle;
    keepSender(dailyGameKey(p.lang, p.mode, p.date), widget.sender);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.puzzle;
    return BankGate(
      lang: p.lang,
      places: p.mode == GameMode.themed,
      equations: p.mode == GameMode.equations,
      builder: (bank) {
        // (the bank is the link's language, or the first when the app does
        // not have it: the day is then that language's)
        // (what the link opens is settled once: the page must not turn into
        // the played day when the game it opened ends)
        final lang = bank.language.code;
        final day = _day ??= dailyLinkDay(lang, p.mode, p.date);
        final played = _played ??=
            keptDailyDay(lang, p.mode, p.date) != null ||
            appState.linkGames.counted.containsKey(
              dailyGameKey(lang, p.mode, p.date),
            );
        if (day == null) {
          return const LinkNote(
            text: 'that puzzle is not out yet',
            child: HomeSwitch(),
          );
        }
        final page = dailyPage(bank, p.mode, day);
        return played ? PlayedBefore(child: page) : page;
      },
    );
  }
}

/// How a sender's game went, for the strip: the try they finished on, or ✕
/// when they did not solve it (with the boards solved, for four boards).
/// [answers] empty: not known (a mastermind), the tries alone.
String senderResult(LinkSender s, List<String> answers) {
  final n = s.guesses.length;
  if (n == 0) return '';
  if (answers.isEmpty || answers.any((a) => a.isEmpty)) return '$n';
  if (answers.length == 1) return s.guesses.last == answers.first ? '$n' : '✕';
  final solved = answers.where(s.guesses.contains).length;
  return solved == answers.length ? '$n' : '✕ $solved of ${answers.length}';
}

/// The strip under the bar of a game that was sent by link: each sender, the
/// initial in their colour, the name and how their game went.
class SendersStrip extends StatelessWidget implements PreferredSizeWidget {
  const SendersStrip({super.key, required this.senders, required this.answers});
  final List<LinkSender> senders;

  /// The words of the game, to tell a sender's result ([senderResult]).
  final List<String> answers;

  @override
  Size get preferredSize => const Size.fromHeight(40);

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    // two senders of one name are told apart by their ids
    final names = <String, int>{};
    for (final s in senders) {
      names[s.shown] = (names[s.shown] ?? 0) + 1;
    }
    return SizedBox(
      height: 40,
      child: ListView(
        key: const ValueKey('senders-strip'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        children: [
          Center(child: Caption('sent by')),
          for (final s in senders) ...[
            const SizedBox(width: 8),
            Container(
              height: 28,
              padding: const EdgeInsets.fromLTRB(4, 0, 10, 0),
              decoration: BoxDecoration(
                border: Border.all(color: c.outlineVariant),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 10,
                    backgroundColor: profileBg(c, s.colour),
                    child: Text(
                      s.shown.characters.first,
                      style: TextStyle(
                        fontSize: captionSize,
                        fontWeight: FontWeight.bold,
                        color: profileFg(c, s.colour),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 118),
                    child: Text(
                      (names[s.shown] ?? 0) > 1
                          ? '${s.shown} ${s.id.substring(0, 2)}'
                          : s.shown,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: captionSize),
                    ),
                  ),
                  if (senderResult(s, answers) case final r
                      when r.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Text(
                      r,
                      style: TextStyle(
                        fontSize: captionSize,
                        color: c.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The senders of the game [key], or none when they cannot be read.
List<LinkSender> sendersOf(String key) {
  try {
    return appState.linkSenders.of(key);
  } catch (e) {
    appLog.w('share', 'could not read the senders: ${e.runtimeType}');
    return const [];
  }
}

/// The identity of a game on its page: a daily by its date, any other game
/// by its words.
String gameKeyOf({
  required String lang,
  required GameMode mode,
  required String date,
  required int length,
  required int tries,
  required List<String> answers,
}) => date.isNotEmpty
    ? dailyGameKey(lang, mode, date)
    : wordsGameKey(lang, mode, length: length, tries: tries, answers: answers);
