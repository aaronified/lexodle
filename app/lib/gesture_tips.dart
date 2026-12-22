/// The tips that teach the hidden gestures of a game, one line under the tries
/// left (issue #281), and when they show.
///
/// A gesture's tip is due when the gesture was not used in the last [gap]
/// games (never used counts) and its tip was not dismissed in them either.
/// Once a tip has been shown [slowAfter] times the gap grows to [longGap].
/// Never more than one tip at once, and between two tips at least [quiet]
/// games with no tip at all.
///
/// The games are counted by [games], the games finished so far: it is also the
/// index of the game being played. Everything here is plain data, kept by the
/// store as JSON.
library;

/// The gestures a tip teaches, in the order they are offered.
enum Gesture {
  /// A double tap on a tile of the row being typed locks its letter.
  lockTile,

  /// A double tap on the submitted guesses (blind: the counts) locks the
  /// greens.
  lockGreens,

  /// A swipe from right to left over the row being typed clears it.
  swipeClear,

  /// A drag along the space key moves the cursor.
  spaceDrag,

  /// A hold on a hint's row buys it.
  holdHint,

  /// A long press on a letter key tells why it is coloured: an extra, taught
  /// as optional.
  longPressKey,
}

/// What is kept of one gesture: how often its tip was shown, and the game it
/// was last used in and its tip last dismissed in (-1: never).
class TipCounts {
  TipCounts({this.shown = 0, this.lastUsed = -1, this.lastDismissed = -1});
  int shown;
  int lastUsed;
  int lastDismissed;

  List<int> toJson() => [shown, lastUsed, lastDismissed];

  /// The counts of [j]; anything that is not three whole numbers is a gesture
  /// never met.
  static TipCounts fromJson(Object? j) {
    if (j is List && j.length == 3 && j.every((v) => v is int)) {
      final [s, u, d] = [for (final v in j) v as int];
      return TipCounts(
        shown: s < 0 ? 0 : s,
        lastUsed: u < -1 ? -1 : u,
        lastDismissed: d < -1 ? -1 : d,
      );
    }
    return TipCounts();
  }
}

class GestureTips {
  GestureTips({
    this.games = 0,
    this.lastTipGame = -1,
    this.tip,
    Map<Gesture, TipCounts>? counts,
  }) : counts = {for (final g in Gesture.values) g: counts?[g] ?? TipCounts()};

  /// The games a gesture may go unused (and its tip undismissed) before its
  /// tip is due again; after [slowAfter] showings, [longGap].
  static const gap = 10;
  static const longGap = 25;
  static const slowAfter = 3;

  /// The games with no tip between two tips.
  static const quiet = 2;

  /// The games finished so far: the index of the game being played.
  int games;

  /// The game the last tip was shown in (-1: none yet), and its gesture.
  int lastTipGame;
  Gesture? tip;

  final Map<Gesture, TipCounts> counts;

  /// Whether the tip of [g] is due: not used, and not dismissed, in the last
  /// [gap] games (or [longGap] once it was shown [slowAfter] times).
  bool due(Gesture g) {
    final c = counts[g]!;
    final window = c.shown >= slowAfter ? longGap : gap;
    bool clear(int last) => last < 0 || games - last > window;
    return clear(c.lastUsed) && clear(c.lastDismissed);
  }

  /// The tip of this game still showing: shown in it, its gesture neither used
  /// nor dismissed since.
  Gesture? get current {
    final g = tip;
    if (g == null || lastTipGame != games) return null;
    final c = counts[g]!;
    if (c.lastUsed == games || c.lastDismissed == games) return null;
    return g;
  }

  /// The tip to show now, of the gestures [available] in the game: the one
  /// showing, or else a due one (the least shown) when [quiet] games with no tip have
  /// passed since the last. A new tip is counted as shown; `changed` is then
  /// true.
  ({Gesture? tip, bool changed}) pick(Set<Gesture> available) {
    final now = current;
    if (now != null) return (tip: now, changed: false);
    if (lastTipGame >= 0 && games - lastTipGame <= quiet) {
      return (tip: null, changed: false);
    }
    // the due tip shown the fewest times, so every gesture has its turn; on a
    // tie, the first in the order of [Gesture]
    Gesture? best;
    for (final g in Gesture.values) {
      if (!available.contains(g) || !due(g)) continue;
      if (best == null || counts[g]!.shown < counts[best]!.shown) best = g;
    }
    if (best == null) return (tip: null, changed: false);
    counts[best]!.shown++;
    lastTipGame = games;
    tip = best;
    return (tip: best, changed: true);
  }

  /// [g] was used in the game being played.
  void used(Gesture g) => counts[g]!.lastUsed = games;

  /// The tip of [g] was dismissed ("got it") in the game being played.
  void dismissed(Gesture g) => counts[g]!.lastDismissed = games;

  /// A game was finished: the next one begins.
  void endGame() => games++;

  Map<String, Object?> toJson() => {
    'games': games,
    'lastTip': lastTipGame,
    if (tip != null) 'tip': tip!.name,
    'g': {for (final e in counts.entries) e.key.name: e.value.toJson()},
  };

  /// The tips kept in [j]; anything unreadable is as for a new player.
  static GestureTips fromJson(Object? j) {
    if (j is! Map) return GestureTips();
    final games = j['games'];
    final last = j['lastTip'];
    final tipName = j['tip'];
    final g = j['g'];
    final n = games is int && games >= 0 ? games : 0;
    return GestureTips(
      games: n,
      lastTipGame: last is int && last >= -1 && last <= n ? last : -1,
      tip: Gesture.values.where((v) => v.name == tipName).firstOrNull,
      counts: {
        for (final v in Gesture.values)
          v: TipCounts.fromJson(g is Map ? g[v.name] : null),
      },
    );
  }
}

/// The line that teaches [g], under the tries left; [blind] games lock their
/// greens on the counts.
String tipText(Gesture g, {bool blind = false}) => switch (g) {
  Gesture.lockTile => 'tip · double tap a tile to lock it',
  Gesture.lockGreens =>
    blind
        ? 'tip · double tap the counts to lock the right places'
        : 'tip · double tap a right place to lock it',
  Gesture.swipeClear => 'tip · swipe left over the row to clear it',
  Gesture.spaceDrag => 'tip · drag the space key to move the cursor',
  Gesture.holdHint => 'tip · in the hints, hold a row to buy it',
  Gesture.longPressKey =>
    'an extra, if you like · long press a key to see its colour',
};
