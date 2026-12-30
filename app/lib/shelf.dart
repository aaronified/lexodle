import 'app_log.dart';
import 'history.dart';
import 'modes.dart';

/// Where a collected word sits on the shelves: the mode that first won it and
/// the month it was won in (the first of it, local time).
class ShelfSlot {
  const ShelfSlot(this.mode, this.month);
  final GameMode mode;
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
