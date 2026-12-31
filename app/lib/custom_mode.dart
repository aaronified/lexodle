import 'app_log.dart';
import 'l10n/tr.dart';
import 'mode_wheel.dart' show modeIconName;
import 'modes.dart';

/// A mode the player puts together: how long the words are, which words can be
/// guessed and which can be the answer, how the answer is drawn, and rules on
/// top of one another. This file is what one is, with no screen and no words.

/// The rules a custom mode can have. The boards are one word when there is no
/// [duo], [quartet] or [relay], and the clock is off without a [limit], a
/// [trial] or [blitz].
enum CustomRule {
  duo,
  quartet,
  relay,
  lockdown,
  liar,
  blind,
  dodge,
  rescue,
  limit,
  trial,
  blitz;

  static const boards = [duo, quartet, relay];
  static const clocks = [limit, trial, blitz];

  /// What changes how a row is played or read.
  static const twists = [lockdown, liar, blind, dodge, rescue];

  /// The mode of the app that has this rule alone, or null for one that is of
  /// custom modes only.
  GameMode? get mode => switch (this) {
    duo => GameMode.duo,
    quartet => GameMode.quartet,
    relay => GameMode.relay,
    lockdown => GameMode.lockdown,
    liar => GameMode.liar,
    blind => GameMode.blind,
    dodge => GameMode.mastermind,
    blitz => GameMode.blitz,
    rescue => GameMode.rescue,
    limit || trial => null,
  };

  String get label => switch (this) {
    limit => tr.customLimit,
    trial => tr.customTrial,
    _ => mode!.label,
  };

  /// What it does, in a line.
  String get sub => switch (this) {
    duo || quartet || relay || lockdown || blind || rescue => mode!.sub,
    liar => tr.customSubLiar,
    dodge => tr.customSubDodge,
    limit => tr.customSubLimit,
    trial => tr.customSubTrial,
    blitz => tr.customSubBlitz,
  };

  String get icon => switch (this) {
    limit => 'clock',
    trial => 'hourglass',
    _ => modeIconName(mode!),
  };
}

/// Why two rules cannot go together.
enum CustomClash {
  /// Both say how many words are hidden.
  boards,

  /// Both are the clock.
  clock,

  /// Each board would lock another letter in the same place, and one guess
  /// goes to all of them.
  lockPlaces,

  /// The places are never shown, so there is nothing to lock.
  lockHidden,

  /// The false colour could lock a wrong letter for good.
  lockLies,

  /// With no colours there is none to be false.
  noColours,

  /// A run against the clock is on one word at a time.
  oneWord;

  /// The reason, short enough for the line of a rule. One board or clock takes
  /// the place of another, so those two are never told.
  String get why => switch (this) {
    boards || clock => '',
    lockPlaces => tr.customWhyLockPlaces,
    lockHidden => tr.customWhyLockHidden(GameMode.blind.label),
    lockLies => tr.customWhyLockLies,
    noColours => tr.customWhyNoColours(GameMode.blind.label),
    oneWord => tr.customWhyOneWord,
  };
}

/// Why [a] and [b] cannot go together, or null when they can.
CustomClash? clashOf(CustomRule a, CustomRule b) {
  if (a == b) return null;
  bool both(Iterable<CustomRule> of) => of.contains(a) && of.contains(b);
  bool pair(CustomRule x, CustomRule y) =>
      (a == x && b == y) || (a == y && b == x);
  if (both(CustomRule.boards)) return CustomClash.boards;
  if (both(CustomRule.clocks)) return CustomClash.clock;
  if (pair(CustomRule.lockdown, CustomRule.duo) ||
      pair(CustomRule.lockdown, CustomRule.quartet)) {
    return CustomClash.lockPlaces;
  }
  if (pair(CustomRule.lockdown, CustomRule.blind)) {
    return CustomClash.lockHidden;
  }
  if (pair(CustomRule.lockdown, CustomRule.liar)) return CustomClash.lockLies;
  if (pair(CustomRule.blind, CustomRule.liar)) return CustomClash.noColours;
  bool run(CustomRule r) => r == CustomRule.trial || r == CustomRule.blitz;
  if ((run(a) && CustomRule.boards.contains(b)) ||
      (run(b) && CustomRule.boards.contains(a))) {
    return CustomClash.oneWord;
  }
  return null;
}

/// How many custom modes are kept.
const customSlots = 3;

/// The lengths and the time limits a custom mode can have.
const customLengths = [4, 5, 6, 7, 8];
const customLimits = [60, 120, 180, 300, 600];

class CustomMode {
  const CustomMode({
    this.length = 5,
    this.level = 1,
    this.hearts = 5,
    this.seconds = 300,
    this.guesses = const ['normal'],
    this.targets = const ['normal'],
    this.draw = Draw.sigmoid,
    this.rules = const {},
    this.fixedTries,
  });

  /// What the slots hold before the player changes them.
  static const starters = [
    CustomMode(rules: {CustomRule.quartet, CustomRule.limit}),
    CustomMode(rules: {CustomRule.trial}),
    CustomMode(rules: {CustomRule.blind, CustomRule.rescue}),
  ];

  final int length;

  /// How hard it is, by the tries: 0 easy to 3 brutal. How many tries that is
  /// depends on the rules ([tries]).
  final int level;

  /// The hearts of a lockdown, and the seconds of a time limit; kept when the
  /// rule is off, for when it is on again.
  final int hearts, seconds;

  /// The word packs, by the ids of [WordPack]: whose words can be guessed, and whose can be
  /// the answer. An answer can always be guessed.
  final List<String> guesses, targets;
  final Draw draw;
  final Set<CustomRule> rules;

  /// The tries a duel was sent with, whatever this version would give.
  final int? fixedTries;

  bool has(CustomRule r) => rules.contains(r);

  /// The mode whose boards these are: classic for one word at a time.
  GameMode get boardMode =>
      CustomRule.boards.where(has).firstOrNull?.mode ?? GameMode.classic;
  int get boards => boardMode.boards;
  bool get multi => boards > 1;
  bool get relay => has(CustomRule.relay);

  /// Word after word until the clock runs out.
  bool get run => has(CustomRule.trial) || has(CustomRule.blitz);

  /// Whether the player gives the rows colours of their own, so that a tap on a
  /// tile means something.
  bool get pencilled => has(CustomRule.blind) || has(CustomRule.liar);

  /// The tries of each level: more where a row tells less.
  static List<int> triesOf(Set<CustomRule> rules) {
    final dim = [
      CustomRule.blind,
      CustomRule.liar,
      CustomRule.dodge,
    ].where(rules.contains).length;
    final base = switch (dim) {
      0 => const [8, 6, 4, 3],
      1 => const [14, 10, 8, 6],
      _ => const [18, 14, 10, 8],
    };
    final extra =
        CustomRule.boards.where(rules.contains).firstOrNull?.mode?.extraTries ??
        0;
    return [for (final t in base) t + extra];
  }

  /// As many guesses as it takes: a rescue starts with rows the player did not
  /// choose.
  bool get unlimited => has(CustomRule.rescue);

  /// The level a blitz is played at: it has no choice of its own, as the
  /// blitz of the app has none.
  static const blitzLevel = 1;

  /// The tries of the game, or in a run those of each word; 0 for no limit. In
  /// a blitz the word before is one of them: with no rule that dims the rows,
  /// [blitzMisses] rows, so [blitzChainTries] guesses after it.
  int get tries => unlimited
      ? 0
      : fixedTries ??
            triesOf(rules)[has(CustomRule.blitz) ? blitzLevel : level];

  /// Why [r] cannot be added to the rules on now, or null when it can (or is on
  /// already).
  CustomClash? clash(CustomRule r) {
    if (has(r)) return null;
    for (final o in rules) {
      // (a board or a clock takes the place of the one there is)
      final why = clashOf(r, o);
      if (why != null &&
          why != CustomClash.boards &&
          why != CustomClash.clock) {
        return why;
      }
    }
    return null;
  }

  /// This mode with [r] on or off. One on takes the place of another board or
  /// clock; one that clashes changes nothing.
  CustomMode turn(CustomRule r, bool on) {
    if (on && clash(r) != null) return this;
    return copyWith(
      rules: {
        for (final o in rules)
          if (o != r && (!on || clashOf(o, r) == null)) o,
        if (on) r,
      },
    );
  }

  CustomMode copyWith({
    int? length,
    int? level,
    int? hearts,
    int? seconds,
    List<String>? guesses,
    List<String>? targets,
    Draw? draw,
    Set<CustomRule>? rules,
  }) => CustomMode(
    length: length ?? this.length,
    level: level ?? this.level,
    hearts: hearts ?? this.hearts,
    seconds: seconds ?? this.seconds,
    guesses: guesses ?? this.guesses,
    targets: targets ?? this.targets,
    draw: draw ?? this.draw,
    rules: rules ?? this.rules,
  );

  /// Its rules in the order they are listed, which name it: "quartet · liar".
  List<CustomRule> get ordered => [
    for (final r in CustomRule.values)
      if (has(r)) r,
  ];
  String get name => rules.isEmpty
      ? GameMode.classic.label
      : [for (final r in ordered) r.label].join(' · ');
  String get icon =>
      rules.isEmpty ? modeIconName(GameMode.classic) : ordered.first.icon;

  /// All of it as the query of an address: kept on the device, and sent with a
  /// duel (which fixes the [tries] too).
  Map<String, String> toQuery({bool duel = false}) => {
    'n': '$length',
    'l': '$level',
    if (duel) 't': '$tries',
    if (has(CustomRule.lockdown) || !duel) 'h': '$hearts',
    if (has(CustomRule.limit) || !duel) 'cd': '$seconds',
    'g': guesses.join('.'),
    'a': targets.join('.'),
    'd': draw.name,
    if (rules.isNotEmpty) 'r': [for (final r in ordered) r.name].join('.'),
  };

  /// Null for one this version cannot play: a rule or a draw it does not know,
  /// two rules that clash, or a number out of range.
  static CustomMode? fromQuery(Map<String, String> q) {
    try {
      final rules = <CustomRule>{
        for (final r in (q['r'] ?? '').split('.'))
          if (r.isNotEmpty) CustomRule.values.byName(r),
      };
      for (final a in rules) {
        if (rules.any((b) => clashOf(a, b) != null)) return null;
      }
      List<String>? packs(String? s) {
        final ids = (s ?? '').split('.');
        return ids.length <= 40 && ids.every(RegExp(r'^[a-z_]{1,20}$').hasMatch)
            ? ids
            : null;
      }

      final length = int.parse(q['n']!), level = int.parse(q['l'] ?? '1');
      final hearts = int.parse(q['h'] ?? '5');
      final seconds = int.parse(q['cd'] ?? '300');
      final tries = q['t'] == null ? null : int.parse(q['t']!);
      final guesses = packs(q['g']), targets = packs(q['a']);
      if (guesses == null ||
          targets == null ||
          !customLengths.contains(length) ||
          level < 0 ||
          level > 3 ||
          hearts < 1 ||
          hearts > 10 ||
          !customLimits.contains(seconds) ||
          (tries != null &&
              (tries < 0 ||
                  tries > 40 ||
                  (tries == 0) != rules.contains(CustomRule.rescue)))) {
        return null;
      }
      return CustomMode(
        length: length,
        level: level,
        hearts: hearts,
        seconds: seconds,
        guesses: guesses,
        targets: targets,
        draw: Draw.values.byName(q['d'] ?? Draw.sigmoid.name),
        rules: rules,
        fixedTries: tries,
      );
    } catch (e) {
      appLog.w('custom', 'could not read a mode: ${e.runtimeType}');
      return null;
    }
  }

  /// As [toQuery], in one text.
  String get code => Uri(queryParameters: toQuery()).query;
  static CustomMode? fromCode(Object? code) {
    if (code is! String) return null;
    try {
      return fromQuery(Uri.splitQueryString(code));
    } catch (e) {
      appLog.w('custom', 'could not read a kept mode: ${e.runtimeType}');
      return null;
    }
  }
}
