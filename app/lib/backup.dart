import 'dart:convert';

import 'colour_vision.dart';
import 'custom_mode.dart' show customSlots;

import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'collection.dart';
import 'daily.dart';
import 'history.dart';
import 'lex.dart';
import 'learn_log.dart';
import 'modes.dart';
import 'playstyle.dart';
import 'saved_words.dart';
import 'reminders.dart' show ReminderSettings;
import 'share_link.dart' show LinkGames;
import 'store.dart';
import 'tiles/legacy.dart';
import 'tiles/ids.dart';

/// The version of the backup file; a file from a later one is refused rather
/// than half understood.
const backupVersion = 2;

/// The largest backup read, so a wrong file is turned away before it is parsed.
/// A full history (10,000 games) is about 7 MB.
const maxBackupBytes = 16000000;

/// Everything the app keeps, as a file: the settings, the statistics and every
/// achievement. It is the persistent storage of the web build, where the
/// browser's own storage can be cleared at any time.
class Backup {
  Backup({
    required this.exported,
    required this.settings,
    required this.stats,
    required this.achievements,
    this.languages,
    this.history,
    this.learn,
    this.words,
    this.collected,
    this.lex,
    this.linkGames,
    this.tiles = const {},
  });

  final DateTime exported;

  /// The styles and textures owned (see [AppState.tilesOwned]).
  final Set<String> tiles;

  /// What each language has of its own: its playstyle, daily calendar and
  /// streak, and achievements. A file from before the daily or the playstyles
  /// has less of it, and from before each language had its own, all of it
  /// under one language (the one it was made in). Null for none.
  final Map<String, LanguageKept>? languages;

  /// Every game played, with its guesses; null in a backup from before the
  /// history, which leaves what is saved alone.
  final History? history;

  /// What learn mode has done; null in a backup from before it, which leaves
  /// what is saved alone.
  final LearnLog? learn;

  /// The saved words (the personal dictionary); null in a backup from before
  /// it, which leaves what is saved alone.
  final SavedWords? words;

  /// The words won, kept like trophies; null in a backup from before them, which
  /// collects them again from the games it holds.
  final Collection? collected;

  /// The lex balance and ledger; null in a backup from before it, which gets
  /// the veterans' starting grant from its achievements.
  final Lex? lex;

  /// The games opened from a link that counted, and the puzzles made; null in
  /// a backup from before they were kept.
  final LinkGames? linkGames;

  /// The settings present in the file (a missing one keeps its current value).
  final Map<String, Object> settings;
  final Stats stats;

  /// The achievements that belong to no language (see [Achievement.global]).
  final Map<String, AchState> achievements;

  /// How many levels of the achievements it has earned, in every language: an
  /// achievement earned twice counts twice.
  int get earned {
    int count(Map<String, AchState> m) =>
        shownAchievements.fold(0, (n, a) => n + (m[a.id]?.times ?? 0));
    return count(achievements) +
        (languages?.values ?? const <LanguageKept>[]).fold(
          0,
          (n, k) => n + count(k.achievements),
        );
  }
}

/// The backup of what [state] holds now, as the text of the file.
String backupToText(AppState state, {DateTime? now}) {
  final stamp = (now ?? DateTime.now()).toUtc().toIso8601String();
  return const JsonEncoder.withIndent('  ').convert({
    'app': 'lexodle',
    'version': backupVersion,
    'exported': stamp,
    'settings': state.settingsJson(),
    ..._progressOf(state),
    // one compact line: indented, a few hundred games would swamp the file
    'history': jsonEncode(state.history.toJson()),
    'words': jsonEncode(state.savedWords.toJson()),
    'linkGames': jsonEncode(state.linkGames.toJson()),
  });
}

/// What the account keeps beside the games (see sync.dart): the backup without
/// them, the settings and the saved words, which are not synced. [save] names
/// this very text, so that a device can tell its own when it comes back.
String progressToText(AppState state, {required String save}) => jsonEncode({
  'app': 'lexodle',
  'version': backupVersion,
  'save': save,
  ..._progressOf(state),
  // (a history row is a number of this device alone)
  'linkGames': jsonEncode(
    LinkGames(
      counted: {
        for (final k in state.linkGames.counted.keys) k: LinkGames.noRow,
      },
      made: state.linkGames.made,
    ).toJson(),
  ),
});

/// The statistics, the achievements, what each language has, and what learn
/// mode, the collection and the lex hold: everything but the games.
Map<String, Object> _progressOf(AppState state) => {
  'stats': state.stats.toJson(),
  // the ones that belong to no language; each language has its own below
  'achievements': {
    for (final e in state.achOf('').entries)
      if (achievementById(e.key)?.global ?? false) e.key: e.value.toJson(),
  },
  'languages': {
    for (final l in state.playedLanguages.toList()..sort())
      l: {
        'playstyle': {
          'current': state.styleIdOf(l),
          'held': state.stylesHeldOf(l).toList()..sort(),
          'changes': state.styleChangesOf(l),
          // the other modes with playstyles have one of their own
          'modes': {
            for (final m in GameMode.values.where(
              (m) => m != GameMode.classic && hasPlaystyle(m),
            ))
              m.name: {
                'current': state.styleIdOf(l, m),
                'held': state.stylesHeldOf(l, m).toList()..sort(),
                'changes': state.styleChangesOf(l, m),
              },
          },
        },
        'daily': {
          'log': state.dailyLogOf(l),
          'best': state.dailyBestOf(l),
          // the daily quartet and relay race have a log and a streak of their own
          for (final m in GameMode.values.where((m) => m != GameMode.classic))
            m.name: {
              'log': state.dailyLogOf(l, m),
              'best': state.dailyBestOf(l, m),
            },
        },
        'achievements': {
          for (final e in state.achOf(l).entries)
            if (!(achievementById(e.key)?.global ?? true))
              e.key: e.value.toJson(),
        },
      },
  },
  'tiles': state.tilesOwned.toList()..sort(),
  'learn': jsonEncode(state.learnLog.toJson()),
  'collection': jsonEncode(state.collection.toJson()),
  'lex': jsonEncode(state.lex.toJson()),
};

/// Saves a backup of everything [state] keeps to a file the player chooses (the
/// settings page's "download", and the update's safety net). True when it was
/// saved, false when the player cancelled. Throws if it could not be written.
Future<bool> saveBackupFile(AppState state, {DateTime? now}) {
  final bytes = Uint8List.fromList(utf8.encode(backupToText(state)));
  return BackupIO.current.save(backupFileName(now ?? DateTime.now()), bytes);
}

/// The file name for a backup made on [day]: lexodle-backup-2026-10-18.json.
String backupFileName(DateTime day) =>
    'lexodle-backup-${day.toIso8601String().substring(0, 10)}.json';

/// Why a file is not taken as a backup.
enum BackupProblem { tooBig, notBackup, damaged, newer }

/// A refused backup: [problem] is what the page words in the player's
/// language, [message] the English of it.
class BackupRefused extends FormatException {
  const BackupRefused(this.problem, super.message);
  final BackupProblem problem;
}

/// Reads and checks the text of a backup file. Throws a [FormatException]
/// whose message is fit to show the player when it is not a backup of this
/// app, is from a later version, or is damaged: a file is taken whole or not
/// at all, never half.
Backup parseBackup(String text) {
  if (text.length > maxBackupBytes) {
    throw const BackupRefused(
      BackupProblem.tooBig,
      'that file is too big to be a backup',
    );
  }
  final Object? raw;
  try {
    raw = jsonDecode(text);
  } on FormatException {
    throw const BackupRefused(
      BackupProblem.notBackup,
      'that file is not a lexodle backup',
    );
  }
  if (raw is! Map || raw['app'] != 'lexodle') {
    throw const BackupRefused(
      BackupProblem.notBackup,
      'that file is not a lexodle backup',
    );
  }
  final version = raw['version'];
  if (version is! int || version < 1) {
    throw const BackupRefused(BackupProblem.damaged, 'that backup is damaged');
  }
  if (version > backupVersion) {
    throw const BackupRefused(
      BackupProblem.newer,
      'that backup was made by a newer version of lexodle',
    );
  }
  const damaged = BackupRefused(
    BackupProblem.damaged,
    'that backup is damaged',
  );
  try {
    final exported = DateTime.tryParse('${raw['exported']}') ?? DateTime.now();
    final settings = _settings(raw['settings']);
    final stats = _stats(raw['stats']);
    final all = _achievements(raw['achievements']);
    final history = _history(raw['history']);
    final isGlobal = {
      for (final a in allAchievements.where((a) => a.global)) a.id,
    };
    Map<String, LanguageKept>? languages;
    if (raw['languages'] != null) {
      // each language's own, and the global achievements beside them
      final rawLangs = raw['languages'];
      if (rawLangs is! Map) _bad('languages');
      languages = {};
      for (final e in rawLangs.entries) {
        final code = e.key;
        if (code is! String || !_langCode.hasMatch(code)) _bad('language');
        final v = e.value;
        if (v is! Map) _bad('language $code');
        final play = _playstyle(v['playstyle']);
        final daily = _daily(v['daily']);
        languages[code] = LanguageKept(
          style: play?.style,
          held: play?.held,
          changes: play?.changes,
          styleModes: _playstyleModes(v['playstyle']),
          dailyLog: daily?.$1,
          dailyBest: daily?.$2,
          dailyModes: _dailyModes(v['daily']),
          achievements: _achievements(v['achievements']),
        );
      }
    } else if (raw['playstyle'] != null ||
        raw['daily'] != null ||
        all.keys.any((k) => !isGlobal.contains(k))) {
      // from before each language had its own: all of it is the language the
      // backup was made in
      final play = _playstyle(raw['playstyle']);
      final daily = _daily(raw['daily']);
      languages = {
        (settings['lang'] as String?) ?? 'en': LanguageKept(
          style: play?.style,
          held: play?.held,
          changes: play?.changes,
          dailyLog: daily?.$1,
          dailyBest: daily?.$2,
          achievements: {
            for (final e in all.entries)
              if (!isGlobal.contains(e.key)) e.key: e.value,
          },
        ),
      };
    }
    return Backup(
      exported: exported,
      settings: settings,
      stats: stats,
      tiles: _tiles(raw, settings),
      achievements: {
        for (final e in all.entries)
          if (isGlobal.contains(e.key)) e.key: e.value,
      },
      languages: languages,
      history: history,
      learn: _learn(raw['learn']),
      words: _words(raw['words']),
      collected: _collected(raw['collection']),
      lex: _lex(raw['lex']),
      linkGames: _linkGames(raw['linkGames']),
    );
  } on FormatException {
    rethrow;
  } catch (_) {
    throw damaged;
  }
}

/// The styles and textures the backup says are owned; one from before they
/// were kept has what its achievements and choices opened by the rules then
/// (see [legacyTiles]).
Set<String> _tiles(Map raw, Map<String, Object> settings) {
  final kept = raw['tiles'];
  if (kept != null) {
    if (kept is! List) _bad('tiles');
    return {
      for (final k in kept)
        if (k is String && isTileKey(k)) k,
    };
  }
  final languages = raw['languages'];
  return legacyTiles(
    achievements: [
      raw['achievements'],
      if (languages is Map)
        for (final v in languages.values)
          if (v is Map) v['achievements'],
    ],
    style: settings['tileStyle'],
    texture: settings['tileTexture'],
    seen: [
      for (final key in ['tilesSeen', 'tilesAnnounced'])
        if (settings[key] case final List l) ...l,
    ],
  );
}

Never _bad(String what) => throw BackupRefused(
  BackupProblem.damaged,
  'that backup is damaged ($what)',
);

Map<String, Object> _settings(Object? raw) {
  if (raw == null) return {};
  if (raw is! Map) _bad('settings');
  final out = <String, Object>{};
  int? integer(String key, int lo, int hi) {
    final v = raw[key];
    if (v == null) return null;
    if (v is! int || v < lo || v > hi) _bad(key);
    return v;
  }

  final lang = raw['lang'];
  if (lang != null) {
    if (lang is! String ||
        !RegExp(r'^[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8})?$').hasMatch(lang)) {
      _bad('lang');
    }
    out['lang'] = lang;
  }
  final length = integer('length', 4, 8);
  if (length != null) out['length'] = length;
  final tries = integer('tries', 1, 12);
  if (tries != null) out['tries'] = tries;
  // (a backup from before the word pool went has a "pool": it is ignored)
  final frequency = raw['useFrequency'];
  if (frequency != null) {
    if (frequency is! bool) _bad('useFrequency');
    out['useFrequency'] = frequency;
  }
  final draw = integer('draw', 0, Draw.values.length - 1);
  if (draw != null) out['draw'] = draw;
  // the draw of each mode: {mode name: draw}
  final draws = raw['draws'];
  if (draws != null) {
    if (draws is! Map) _bad('draws');
    final known = {for (final m in GameMode.values) m.name};
    for (final e in draws.entries) {
      final v = e.value;
      if (!known.contains(e.key) ||
          v is! int ||
          v < 0 ||
          v >= Draw.values.length) {
        _bad('draws');
      }
    }
    out['draws'] = {
      for (final e in draws.entries) e.key as String: e.value as int,
    };
  }
  final hearts = integer('hearts', 1, 10);
  if (hearts != null) out['hearts'] = hearts;
  final blindTries = integer('blindTries', 1, 20);
  if (blindTries != null) out['blindTries'] = blindTries;
  final eqTries = integer('eqTries', 1, 12);
  if (eqTries != null) out['eqTries'] = eqTries;
  final blindAssist = raw['blindAssist'];
  if (blindAssist != null) {
    if (blindAssist is! bool) _bad('blindAssist');
    out['blindAssist'] = blindAssist;
  }
  final helper = integer('helper', 0, Helper.values.length - 1);
  if (helper != null) out['helper'] = helper;
  final mode = integer('mode', 0, GameMode.values.length - 1);
  if (mode != null) out['mode'] = mode;
  final share = integer('share', 0, maxShare);
  if (share != null) out['share'] = share;
  final theme = integer('theme', 0, AppState.maxThemeIndex);
  if (theme != null) out['theme'] = theme;
  final black = raw['black'];
  if (black != null) {
    if (black is! bool) _bad('black');
    out['black'] = black;
  }
  final colourBlind = raw['colourBlind'];
  if (colourBlind != null) {
    if (colourBlind is! bool) _bad('colourBlind');
    out['colourBlind'] = colourBlind;
  }
  final vision = raw['colourVision'];
  if (vision != null) {
    if (vision is! String || ColourVision.named(vision) == null) {
      _bad('colourVision');
    }
    out['colourVision'] = vision;
  }
  final tileStyle = integer('tileStyle', 0, tileStyleNames.length - 1);
  if (tileStyle != null) out['tileStyle'] = tileStyle;
  for (final (key, known) in [
    ('tileTexture', tileTextureNames),
    ('tileFont', tileFonts.keys),
  ]) {
    final v = raw[key];
    if (v != null) {
      if (v is! String || !known.contains(v)) _bad(key);
      out[key] = v;
    }
  }
  for (final key in ['tilesSeen', 'tilesAnnounced']) {
    final v = raw[key];
    if (v != null) {
      if (v is! List || v.any((e) => e is! String)) _bad(key);
      out[key] = [for (final e in v) e as String];
    }
  }
  final squishModes = raw['squishModes'];
  if (squishModes != null) {
    final known = {for (final m in GameMode.values) m.name};
    if (squishModes is! List ||
        squishModes.any((n) => n is! String || !known.contains(n))) {
      _bad('squishModes');
    }
    out['squishModes'] = [for (final n in squishModes) n as String];
  }
  final langsLinked = raw['langsLinked'];
  if (langsLinked != null) {
    if (langsLinked is! bool) _bad('langsLinked');
    out['langsLinked'] = langsLinked;
  }
  final uiLang = raw['uiLang'];
  if (uiLang != null) {
    if (uiLang is! String ||
        (uiLang != AppState.followPhone && !_langCode.hasMatch(uiLang))) {
      _bad('uiLang');
    }
    out['uiLang'] = uiLang;
  }
  final seen = raw['seenHowTo'];
  if (seen != null) {
    if (seen is! bool) _bad('seenHowTo');
    out['seenHowTo'] = seen;
  }
  // the modes whose lesson was finished: a list of mode names
  // the slots of the custom modes; one this version cannot read stays in its
  // place, and shows as it shipped
  final custom = raw['customModes'];
  if (custom != null) {
    if (custom is! List ||
        custom.length > customSlots ||
        custom.any((c) => c is! String || c.length > 1000)) {
      _bad('customModes');
    }
    out['customModes'] = [for (final c in custom) c as String];
  }
  final taught = raw['modesTaught'];
  if (taught != null) {
    final known = {for (final m in GameMode.values) m.name};
    if (taught is! List ||
        taught.any((n) => n is! String || !known.contains(n))) {
      _bad('modesTaught');
    }
    out['modesTaught'] = [for (final n in taught) n as String];
  }
  final introSeen = raw['dailyIntroSeen'];
  if (introSeen != null) {
    if (introSeen is! bool) _bad('dailyIntroSeen');
    out['dailyIntroSeen'] = introSeen;
  }
  final cards = raw['introCardsDone'];
  if (cards != null) {
    if (cards is! List || cards.any((n) => n is! String)) {
      _bad('introCardsDone');
    }
    out['introCardsDone'] = [for (final n in cards) n as String];
  }
  // the skip of the first run and "show everything now" (issue #253)
  for (final k in const [
    'skippedFirstRun',
    'firstRunToured',
    'showEverything',
  ]) {
    final v = raw[k];
    if (v == null) continue;
    if (v is! bool) _bad(k);
    out[k] = v;
  }
  // the reminders: read as the settings read them (anything off falls back)
  final reminders = raw['reminders'];
  if (reminders != null) {
    if (reminders is! Map) _bad('reminders');
    out['reminders'] = ReminderSettings.fromJson(reminders).toJson();
  }
  // the reminders of each language
  final byLang = raw['remindersByLang'];
  if (byLang != null) {
    if (byLang is! Map) _bad('remindersByLang');
    out['remindersByLang'] = {
      for (final e in byLang.entries)
        if (e.key is String && _langCode.hasMatch(e.key as String))
          e.key as String: ReminderSettings.fromJson(e.value).toJson(),
    };
  }
  return out;
}

const _bigCount = 100000000;
final _langCode = RegExp(r'^[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8})?$');

Stats _stats(Object? raw) {
  if (raw == null) return Stats();
  if (raw is! Map) _bad('statistics');
  for (final k in const ['played', 'wins', 'streak', 'bestStreak']) {
    final v = raw[k];
    if (v != null && (v is! int || v < 0 || v > _bigCount)) _bad(k);
  }
  final stats = Stats.fromJson(raw.cast<String, dynamic>());
  if (stats.wins > stats.played) _bad('more wins than games');
  return stats;
}

Map<String, AchState> _achievements(Object? raw) {
  if (raw == null) return {};
  if (raw is! Map) _bad('achievements');
  final known = {for (final a in allAchievements) a.id};
  final out = <String, AchState>{};
  for (final e in raw.entries) {
    // an achievement this version does not have is left out, not an error
    if (!known.contains(e.key)) continue;
    final v = e.value;
    if (v is! Map) _bad('${e.key}');
    final s = AchState.fromJson(v.cast<String, dynamic>());
    if (s.times < 0 || s.times > _bigCount || s.progress < 0) _bad('${e.key}');
    out[e.key as String] = s;
  }
  return out;
}

/// The playstyle, or null when the file has none. A style this version does not
/// have is left out rather than refused, as an unknown achievement is.
({String? style, Set<String> held, int changes})? _playstyle(Object? raw) {
  if (raw == null) return null;
  if (raw is! Map) _bad('playstyle');
  final current = raw['current'];
  if (current != null && current is! String) _bad('playstyle');
  final held = raw['held'] ?? const [];
  if (held is! List || held.length > 100) _bad('playstyle');
  final changes = raw['changes'] ?? 0;
  if (changes is! int || changes < 0 || changes > _bigCount) {
    _bad('playstyle changes');
  }
  return (
    style: playstyleById(current as String?)?.id,
    held: {
      for (final h in held)
        if (h is String && playstyleById(h) != null) h,
    },
    changes: changes,
  );
}

/// The playstyles of the modes beside classic, by mode name; a mode this version
/// has no playstyles for is left out.
Map<String, ({String? style, Set<String> held, int changes})> _playstyleModes(
  Object? raw,
) {
  if (raw is! Map || raw['modes'] == null) return const {};
  final modes = raw['modes'];
  if (modes is! Map) _bad('playstyle modes');
  final out = <String, ({String? style, Set<String> held, int changes})>{};
  for (final m in GameMode.values) {
    if (m == GameMode.classic || !hasPlaystyle(m) || modes[m.name] == null) {
      continue;
    }
    final one = _playstyle(modes[m.name]);
    if (one != null) out[m.name] = one;
  }
  return out;
}

/// The history, or null when the file has none. It is a line of JSON inside the
/// file (or, as a plain object, the same thing).
History? _history(Object? raw) {
  if (raw == null) return null;
  try {
    return History.fromJson(raw is String ? jsonDecode(raw) : raw);
  } on FormatException {
    _bad('history');
  }
}

/// The learn log, or null when the file has none. Entries that are not events
/// are left out rather than refusing the file.
LearnLog? _learn(Object? raw) {
  if (raw == null) return null;
  try {
    return LearnLog.fromJson(raw is String ? jsonDecode(raw) : raw);
  } on FormatException {
    _bad('learn');
  }
}

/// The saved words, or null when the file has none. Entries that are not words
/// are left out rather than refusing the file.
SavedWords? _words(Object? raw) {
  if (raw == null) return null;
  try {
    return SavedWords.fromJson(raw is String ? jsonDecode(raw) : raw);
  } on FormatException {
    _bad('words');
  }
}

/// The collected words, or null when the file has none.
Collection? _collected(Object? raw) {
  if (raw == null) return null;
  try {
    return Collection.fromJson(raw is String ? jsonDecode(raw) : raw);
  } on FormatException {
    _bad('collection');
  }
}

/// The games counted from a link, or null when the file has none. Entries that
/// are not games are left out rather than refusing the file.
LinkGames? _linkGames(Object? raw) {
  if (raw == null) return null;
  try {
    return LinkGames.fromJson(raw is String ? jsonDecode(raw) : raw);
  } on FormatException {
    _bad('link games');
  }
}

/// The lex, or null when the file has none.
Lex? _lex(Object? raw) {
  if (raw == null) return null;
  try {
    return Lex.fromJson(raw is String ? jsonDecode(raw) : raw);
  } on FormatException {
    _bad('lex');
  }
}

/// The daily log and best streak, or null when the file has none.
(Map<String, int>, int)? _daily(Object? raw) {
  if (raw == null) return null;
  if (raw is! Map) _bad('daily');
  final log = <String, int>{};
  final rawLog = raw['log'];
  if (rawLog != null) {
    if (rawLog is! Map) _bad('daily log');
    final date = RegExp(r'^\d{4}-\d{2}-\d{2}$');
    for (final e in rawLog.entries) {
      final k = e.key, v = e.value;
      if (k is! String || !date.hasMatch(k)) _bad('daily date');
      if (v is! int || v < dailySkipped || v > dailyDouble) _bad('daily day');
      log[k] = v;
    }
  }
  final best = raw['best'] ?? 0;
  if (best is! int || best < 0 || best > _bigCount) _bad('best streak');
  return (log, best);
}

/// The daily log and best streak of the quartet and the relay race in a
/// language's daily, by mode name; none for a file from before they had one.
Map<String, (Map<String, int>, int)> _dailyModes(Object? raw) {
  if (raw is! Map) return const {};
  return {
    for (final m in GameMode.values.where((m) => m != GameMode.classic))
      if (raw[m.name] != null) m.name: _daily(raw[m.name])!,
  };
}

/// A file the player chose to restore.
class BackupFile {
  const BackupFile(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
}

/// Saving and choosing the backup file. The app uses the system's own pickers;
/// tests put a fake one in [current].
abstract class BackupIO {
  static BackupIO current = FilePickerBackupIO();

  /// Saves [bytes] as [fileName]; true when it was, false when cancelled.
  Future<bool> save(String fileName, Uint8List bytes);

  /// Lets the player choose a file; null when cancelled.
  Future<BackupFile?> pick();
}

class FilePickerBackupIO implements BackupIO {
  @override
  Future<bool> save(String fileName, Uint8List bytes) async {
    final saved = await FilePicker.saveFile(
      dialogTitle: 'save your backup',
      fileName: fileName,
      bytes: bytes,
      mimeType: 'application/json',
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    // in a browser the file goes straight to downloads and there is nothing
    // to report back
    return saved != null || kIsWeb;
  }

  @override
  Future<BackupFile?> pick() async {
    final f = await FilePicker.pickFile(
      dialogTitle: 'choose a lexodle backup',
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (f == null) return null;
    final size = await f.length();
    if (size != null && size > maxBackupBytes) {
      throw const BackupRefused(
        BackupProblem.tooBig,
        'that file is too big to be a backup',
      );
    }
    return BackupFile(f.name, await f.readAsBytes());
  }
}
