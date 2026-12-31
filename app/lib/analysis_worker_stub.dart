import 'dart:typed_data';

import 'bundled_opening.dart';
import 'logic.dart';
import 'precomputed.dart';

/// No threads here: the analysis runs where it is called. The opening of a
/// list is a minute of work here, so the published one is fetched first (the
/// precompute workflow keeps it); when there is none, it is worked out.
Future<Landscape> analyse(
  List<String> eligible,
  List<String> candidates,
  int k,
  Map<String, int>? weights,
  String? answer,
  bool blind,
  bool useDisk, [
  HeldOpening? bundled,
]) async {
  OpeningDisk? disk = bundled;
  if (disk == null &&
      useDisk &&
      eligible.length > 2 &&
      candidates.length * eligible.length >= openingCells) {
    final key = openingKeyOf(eligible, candidates, weights, blind);
    final bytes = await fetchPrecomputedOpening(key);
    if (bytes != null) disk = HeldOpening(key, bytes);
  }
  return analyseGuesses(
    eligible,
    candidates,
    k: k,
    weights: weights,
    answer: answer,
    blind: blind,
    disk: disk,
  );
}

/// No threads here: scored where it is called.
Future<Float64List> scoreOnPool(
  List<String> board,
  List<String> words,
  Map<String, int>? weights,
) async => scoreChunk(board, weights, false, words, null);

/// No threads on the web: here.
Future<T> runElsewhere<T>(Future<T> Function() job) => job();
