import 'app_log.dart';
import 'history.dart';
import 'modes.dart';
import 'saved_words.dart';

/// Where a collected word sits on the shelves: the mode that first won it and
/// the month it was won in (the first of it, local time).
class ShelfSlot {
  const ShelfSlot(this.mode, this.month);

  /// Null for a saved word that no game of the history had.
  final GameMode? mode;
  final DateTime month;
}

/// The slot of every won word the history knows, by `lang<tab>word`. The
/// collection keeps words only, so the mode and the month are read from the
/// games; a word won before the history was kept has no slot.
Map<String, ShelfSlot> shelfSlots(History history) {
  final out = <String, ShelfSlot>{};
  try {
    for (final g in history.games) {
      if (!g.won) continue;
      final day = g.daily.isEmpty || g.past ? null : DateTime.tryParse(g.daily);
      final at = day ?? DateTime.fromMillisecondsSinceEpoch(g.at);
      final slot = ShelfSlot(g.mode, DateTime(at.year, at.month));
      for (final a in history.foundAnswers(g)) {
        out.putIfAbsent('${g.lang}\t$a', () => slot);
      }
    }
  } catch (e) {
    appLog.w('shelf', 'could not read the history: ${e.runtimeType}');
  }
  return out;
}

/// The slot of every saved word, by `lang<tab>word`: the month it was saved in,
/// and the mode that first won it, as in the collection, else the one that first
/// missed it (a lost game's word can be saved too).
Map<String, ShelfSlot> savedSlots(Iterable<SavedWord> words, History history) {
  final out = <String, ShelfSlot>{};
  try {
    final won = shelfSlots(history);
    final missed = <String, GameMode>{};
    for (final g in history.games) {
      for (final a in g.answers) {
        missed.putIfAbsent('${g.lang}\t$a', () => g.mode);
      }
    }
    for (final w in words) {
      final at = DateTime.tryParse(w.date);
      if (at == null) continue;
      final key = '${w.lang}\t${w.word}';
      out[key] = ShelfSlot(
        won[key]?.mode ?? missed[key],
        DateTime(at.year, at.month),
      );
    }
  } catch (e) {
    appLog.w('shelf', 'could not place the saved words: ${e.runtimeType}');
  }
  return out;
}

/// [keys] by month, newest month first, keeping their order within a month;
/// those with no slot come last, under null.
List<(DateTime?, List<String>)> shelvesOf(
  List<String> keys,
  ShelfSlot? Function(String key) slotOf,
) {
  final months = <DateTime, List<String>>{};
  final undated = <String>[];
  for (final k in keys) {
    final s = slotOf(k);
    if (s == null) {
      undated.add(k);
    } else {
      (months[s.month] ??= []).add(k);
    }
  }
  final order = months.keys.toList()..sort((a, b) => b.compareTo(a));
  return [
    for (final m in order) (m, months[m]!),
    if (undated.isNotEmpty) (null, undated),
  ];
}
