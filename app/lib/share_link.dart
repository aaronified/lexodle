import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart' show listEquals;

import 'app_log.dart';
import 'daily.dart';
import 'history.dart';
import 'logic.dart' show Mark;
import 'modes.dart';
import 'profile.dart';
import 'puzzle.dart';
import 'rescue.dart' show rescueWords;
import 'l10n/tr.dart';

/// Sharing a finished game (#284): who sent it and how they played it, which a
/// link carries on top of the game it names, the text that goes with the link,
/// and the identity of a game, so the same game is never played and counted
/// twice on one phone.
///
/// The link is the sync: nothing goes through a server. On top of the game
/// (a daily by its date, any other game by its words, hashed) it carries the
/// sender's name (`by=`, may be left out), a short id made once per install
/// (`id=`), the avatar colour (`c=`), the guesses (`r=`, obfuscated so a
/// chat does not show the answer), the tries made after a hint (`x=`) and, for
/// a blind game, the colours the sender had on their guesses (`p=`, hidden as
/// the guesses are).
/// None of it is ever logged.

/// The longest id; ids are [senderIdLength] letters and digits.
const senderIdLength = 4;

/// How long the senders of a game are kept: as long as the history shows.
const senderKeepDays = 30;

final _idRe = RegExp('^[a-z0-9]{$senderIdLength}\$');

/// A new sender id: [senderIdLength] random letters and digits.
String newSenderId([Random? rng]) {
  const abc = 'abcdefghijklmnopqrstuvwxyz0123456789';
  final r = rng ?? Random.secure();
  return String.fromCharCodes([
    for (var i = 0; i < senderIdLength; i++)
      abc.codeUnitAt(r.nextInt(abc.length)),
  ]);
}

/// Who shared a game, and the guesses they made.
class LinkSender {
  LinkSender({
    String name = '',
    required this.id,
    int colour = 0,
    this.guesses = const [],
    this.hinted = const [],
    this.colours = const [],
  }) : name = _clip(name.trim()),
       colour = colour >= 0 && colour < profileColours ? colour : 0;

  /// The name the sender gave ('' when they left it out).
  final String name;

  /// The id of the sender's install, which tells two senders of one name apart.
  final String id;

  /// The avatar colour (see profileBg).
  final int colour;

  /// The guesses, in order.
  final List<String> guesses;

  /// The guesses (from 0) made after a hint.
  final List<int> hinted;

  /// A blind game's colours as the sender left them, a string for each guess
  /// with a [colourCode] for each tile. Empty for any other game, and when
  /// nothing was coloured.
  final List<String> colours;

  static final _hintedRe = RegExp(r'^\d{1,2}(\.\d{1,2}){0,99}$');

  static String _clip(String n) => n.runes.length > profileNameMax
      ? String.fromCharCodes(n.runes.take(profileNameMax))
      : n;

  /// The name to show: the name, or "someone" when it was left out.
  String get shown => name.isEmpty ? tr.sharedSomeone : name;

  /// The query the link carries for the sender.
  String get query =>
      '${name.isEmpty ? '' : 'by=${Uri.encodeQueryComponent(name)}&'}'
      'id=$id&c=$colour'
      '${guesses.isEmpty ? '' : '&r=${hideGuesses(guesses)}'}'
      '${hinted.isEmpty ? '' : '&x=${hinted.join('.')}'}'
      '${colours.isEmpty ? '' : '&p=${hideGuesses(colours)}'}';

  /// The sender a link's query names, or null when it names none (no id, or a
  /// damaged one). A damaged name, colour or guesses are left out.
  static LinkSender? parse(Map<String, String> q) {
    try {
      final id = q['id'];
      if (id == null || !_idRe.hasMatch(id)) return null;
      final r = q['r'], x = q['x'], p = q['p'];
      return LinkSender(
        name: q['by'] ?? '',
        id: id,
        colour: int.tryParse(q['c'] ?? '') ?? 0,
        guesses: r == null || r.isEmpty
            ? const []
            : (revealGuesses(r) ?? const []),
        hinted: x == null || !_hintedRe.hasMatch(x)
            ? const []
            : [for (final i in x.split('.')) int.parse(i)],
        colours: p == null || p.isEmpty
            ? const []
            : _colourRows(revealGuesses(p)),
      );
    } catch (e) {
      appLog.w('share', 'could not read a sender: ${e.runtimeType}');
      return null;
    }
  }

  Map<String, dynamic> toJson() => {
    'n': name,
    'id': id,
    'c': colour,
    'g': guesses,
    if (hinted.isNotEmpty) 'x': hinted,
    if (colours.isNotEmpty) 'm': colours,
  };

  static LinkSender? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'],
        n = j['n'],
        c = j['c'],
        g = j['g'],
        x = j['x'],
        m = j['m'];
    if (id is! String || !_idRe.hasMatch(id)) return null;
    return LinkSender(
      name: n is String ? n : '',
      id: id,
      colour: c is int ? c : 0,
      guesses: g is List ? [for (final w in g) '$w'] : const [],
      hinted: x is List ? x.whereType<int>().toList() : const [],
      colours: m is List ? _colourRows([for (final w in m) '$w']) : const [],
    );
  }
}

/// The letter of a tile's colour in a link: green, yellow, grey or none.
String colourCode(Mark? m) => switch (m) {
  Mark.correct => 'g',
  Mark.present => 'y',
  Mark.absent => 'x',
  null => '-',
};

/// The colour a [colourCode] stands for.
Mark? colourOf(String code) => switch (code) {
  'g' => Mark.correct,
  'y' => Mark.present,
  'x' => Mark.absent,
  _ => null,
};

List<String> _colourRows(List<String>? rows) =>
    rows != null && rows.every(RegExp(r'^[gyx-]+$').hasMatch) ? rows : const [];

/// The link to share, [link] with [sender] on it (null: the game alone, and so
/// is a link that names no game).
String linkWithSender(String link, LinkSender? sender) =>
    sender == null || !link.contains('?') ? link : '$link&${sender.query}';

const _veil = 'lexodle-share';

/// The guesses in a form a chat does not show at a glance: the words joined
/// by dots, each byte turned by a fixed key, in url-safe base64. It hides the
/// words from a reader, not from someone who decodes it.
String hideGuesses(List<String> guesses) {
  final bytes = utf8.encode(guesses.join('.'));
  final key = utf8.encode(_veil);
  return base64Url
      .encode([
        for (var i = 0; i < bytes.length; i++) bytes[i] ^ key[i % key.length],
      ])
      .replaceAll('=', '');
}

/// The guesses [hideGuesses] hid, or null when [s] is not such a thing.
List<String>? revealGuesses(String s) {
  try {
    if (s.length > 2000) return null;
    final padded = s.padRight((s.length + 3) ~/ 4 * 4, '=');
    final bytes = base64Url.decode(padded);
    final key = utf8.encode(_veil);
    final text = utf8.decode([
      for (var i = 0; i < bytes.length; i++) bytes[i] ^ key[i % key.length],
    ]);
    final words = text.split('.');
    if (words.length > 40 || words.any((w) => w.isEmpty || w.length > 40)) {
      return null;
    }
    // letters, or the digits and signs of an equation
    final ok = RegExp(r'^[\p{L}0-9+\-*/=]+$', unicode: true);
    return words.every(ok.hasMatch) ? words : null;
  } catch (e) {
    appLog.w('share', 'could not read the guesses: ${e.runtimeType}');
    return null;
  }
}

/// The words a rescue opens with, from the `o` of a link or a versus (hidden as
/// the guesses are); none when they are not there, or are not words of [length].
/// The game then works them out again (see rescueOf).
List<String> givenOf(String? hidden, GameMode mode, int length) {
  if (mode != GameMode.rescue || hidden == null) return const [];
  final given = revealGuesses(hidden);
  return given != null &&
          given.length <= rescueWords &&
          given.every((w) => w.length == length)
      ? given
      : const [];
}

/// The identity of a daily: the same day of the same mode in the same
/// language is one game, whoever sends it.
String dailyGameKey(String lang, GameMode mode, String date) =>
    'd|$lang|${mode.name}|$date';

/// The identity of any other game: its language, mode, length, tries and
/// words (hashed, as a link has them). A random game, a made puzzle and a
/// past daily played after its date are all named this way.
String wordsGameKey(
  String lang,
  GameMode mode, {
  required int length,
  required int tries,
  required List<String> answers,
}) =>
    'w|$lang|${mode.name}|$length|$tries|'
    '${answers.map(wordHash).join('.')}';

/// The game of the history that is this game, if it was played on this phone
/// (scored or not): the same language, mode, length, tries and words; the
/// latest one is taken. (A daily opened after its date is found by its date:
/// see keptDailyDay.)
GameRow? playedGameOf(
  History history, {
  required String lang,
  required GameMode mode,
  required int length,
  required int tries,
  required List<String> answers,
}) {
  try {
    for (var i = history.games.length - 1; i >= 0; i--) {
      final g = history.games[i];
      if (g.lang == lang &&
          g.mode == mode &&
          g.length == length &&
          g.tries == tries &&
          listEquals(g.answers, answers)) {
        return g;
      }
    }
  } catch (e) {
    appLog.w('share', 'could not search the history: ${e.runtimeType}');
  }
  return null;
}

/// The senders kept for each game, by its identity: each opened link is kept
/// once per sender id (a newer link from the same id replaces the older one),
/// for [senderKeepDays] days. Not backed up, never logged.
class LinkSenders {
  LinkSenders([Map<String, List<(int, LinkSender)>>? byGame])
    : _byGame = byGame ?? {};

  final Map<String, List<(int, LinkSender)>> _byGame;

  /// The senders of the game [key], in the order their links were opened.
  List<LinkSender> of(String key) => [
    for (final (_, s) in _byGame[key] ?? const <(int, LinkSender)>[]) s,
  ];

  /// Keeps [sender] for the game [key], opened at [at] (ms since the epoch);
  /// forgets what is older than [senderKeepDays].
  void add(String key, LinkSender sender, int at) {
    final list = _byGame.putIfAbsent(key, () => []);
    list.removeWhere((e) => e.$2.id == sender.id);
    list.add((at, sender));
    prune(at);
  }

  void prune(int now) {
    final cut = now - senderKeepDays * Duration.millisecondsPerDay;
    for (final l in _byGame.values) {
      l.removeWhere((e) => e.$1 < cut);
    }
    _byGame.removeWhere((_, l) => l.isEmpty);
  }

  Map<String, dynamic> toJson() => {
    for (final e in _byGame.entries)
      e.key: [
        for (final (at, s) in e.value) {'at': at, ...s.toJson()},
      ],
  };

  static LinkSenders fromJson(Object? j) {
    final out = <String, List<(int, LinkSender)>>{};
    if (j is! Map) return LinkSenders(out);
    for (final e in j.entries) {
      final list = e.value;
      if (e.key is! String || list is! List) continue;
      for (final x in list) {
        final s = LinkSender.fromJson(x);
        final at = x is Map ? x['at'] : null;
        if (s == null || at is! int) continue;
        out.putIfAbsent(e.key as String, () => []).add((at, s));
      }
    }
    return LinkSenders(out);
  }
}

/// The games opened from a link that counted on this install, by their identity
/// ([dailyGameKey], [wordsGameKey]), so that none counts twice, whatever became
/// of its history row; and the puzzles made here, which are not scored for
/// their maker. Kept with the settings and in a backup, never logged.
class LinkGames {
  LinkGames({Map<String, int>? counted, Set<String>? made})
    : counted = counted ?? {},
      made = made ?? {};

  /// The history id of each game that counted, or [noRow] when it has none (it
  /// was lost before any guess, or its row is gone).
  final Map<String, int> counted;
  static const noRow = -1;

  /// The puzzles made on this install.
  final Set<String> made;

  /// These games after a backup holding [kept] (null: it has none) and its
  /// history were restored: a game that counted here never counts again, but
  /// its row is only known when the backup has it, as ids are of a history.
  LinkGames restoredWith(LinkGames? kept) => LinkGames(
    counted: {for (final k in counted.keys) k: noRow, ...?kept?.counted},
    made: {...made, ...?kept?.made},
  );

  Map<String, dynamic> toJson() => {'counted': counted, 'made': made.toList()};

  /// Reads what [toJson] wrote; an entry that is not one is left out.
  static LinkGames fromJson(Object? j) {
    final out = LinkGames();
    if (j is! Map) return out;
    final c = j['counted'], m = j['made'];
    if (c is Map) {
      for (final e in c.entries) {
        final k = e.key, v = e.value;
        if (k is String && v is int && v >= noRow) out.counted[k] = v;
      }
    }
    if (m is List) out.made.addAll(m.whereType<String>());
    return out;
  }
}

/// One try of a shared game: its skill and luck, its risk where the mode has
/// it, and whether a hint came before it.
class ShareTry {
  const ShareTry(this.skill, {this.luck, this.risk, this.hinted = false});
  final double skill;
  final double? luck;
  final double? risk;
  final bool hinted;
}

/// What the text of a shared game says: no grid of coloured squares (decision
/// for #284: players know their friends' openers, the squares only repeat
/// them), only who, the day, the result, the totals and each try's numbers.
class ShareResult {
  const ShareResult({
    required this.mode,
    required this.result,
    required this.tries,
    this.date = '',
    this.skill,
    this.luck,
    this.risk,
    this.hasRisk = true,
    this.hasLuck = true,
    this.extra = const [],
    this.hints = 0,
  });

  final GameMode mode;

  /// The date of the daily, or '' for any other game.
  final String date;

  /// "solved in 4 of 6", "solved all 4 in 6 of 9", "not solved in 6"
  final String result;

  /// More lines under the result (a quartet's boards).
  final List<String> extra;

  /// The totals: the mean skill, luck and risk (null: not known).
  final double? skill;
  final double? luck;
  final double? risk;

  /// Whether the mode has risk (a quartet or a relay race has none) and luck
  /// (a mastermind that kept the largest pool has none).
  final bool hasRisk;
  final bool hasLuck;

  /// The hints used.
  final int hints;

  final List<ShareTry> tries;

  /// The text sent, the [link] last; [name] first when it is given.
  String text({String name = '', required String link}) {
    String num(double? v) => v == null ? '–' : v.round().toString();
    String lk(double? v) {
      if (v == null) return '–';
      final r = v.round();
      return r == 0 ? '0%' : (r > 0 ? '+$r%' : '\u2212${-r}%');
    }

    String line(double? s, double? l, double? r) =>
        [num(s), if (hasLuck) lk(l), if (hasRisk) num(r)].join(' · ');
    final head = [
      if (name.trim().isNotEmpty) name.trim(),
      date.isEmpty ? 'lexodle' : tr.homeShareDaily,
      if (date.isNotEmpty) dailyDateLabel(date),
    ].join(' · ');
    final what = [
      mode.label,
      result,
      if (hints > 0) tr.homeShareHints(hints),
    ].join(' · ');
    final names = [
      tr.gameSkill,
      if (hasLuck) tr.gameLuck,
      if (hasRisk) tr.gameRisk,
    ];
    final totals = [
      tr.gameSkillValue(num(skill)),
      if (hasLuck) tr.gameLuckValue(lk(luck)),
      if (hasRisk) tr.homeRiskValue(num(risk)),
    ].join(' · ');
    return [
      head,
      what,
      ...extra,
      if (tries.isNotEmpty) totals,
      if (tries.isNotEmpty) '',
      if (tries.isNotEmpty) tr.homeEachTry(names.join(' · ')),
      for (final (i, t) in tries.indexed)
        '${i + 1}  ${line(t.skill, t.luck, t.risk)}'
            '${t.hinted ? tr.homeHintMark : ''}',
      '',
      link,
    ].join('\n');
  }
}

/// The puzzle link of a daily: its language, mode and date. The receiver's app
/// works the day out again, so the words need not go in it.
String dailyLink(String lang, GameMode mode, String date) =>
    Puzzle.daily(lang, mode, date).link;
