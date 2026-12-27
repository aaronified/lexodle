import 'dart:math';

import 'app_log.dart';
import 'root_meaning.dart' show rootsOf;
import 'wiktionary.dart';

/// Looks the answer of a game up ahead of its end, so the end screen has it at
/// once, without ever showing which word it is.
///
/// A lookup names its word in the request, so one made for the answer alone
/// would show the answer to anyone watching the requests. This only ever looks
/// up the words that every clue so far still allows (and that can be an
/// answer): the very list a player can work out from the colours. It starts
/// once that list is [limit] words or fewer, takes the words in a random order
/// and skips any that the next clue rules out, so what is asked for says
/// nothing that the colours did not. When the game ends, [finish] looks up the
/// answer itself if it was not among them (a lucky early win), which is the
/// only lookup that waits.
class AnswerLookup {
  AnswerLookup(
    this.lang,
    this.section, {
    this.limit = 10,
    Wiktionary? wiktionary,
    Random? random,
  }) : _wikt = wiktionary ?? Wiktionary.shared,
       _rng = random ?? Random();

  final String lang;
  final String section;

  /// The most words looked up ahead.
  final int limit;

  final Wiktionary _wikt;
  final Random _rng;

  Set<String> _live = const {};
  final _done = <String>{};
  bool _running = false;
  bool _stopped = false;

  /// The words still possible: [possible] is every word that fits all the
  /// clues so far and can be an answer. Looks them up when there are few
  /// enough; does nothing while there are more.
  void offer(Iterable<String> possible) {
    if (_stopped || !prefetchDefinitions) return;
    try {
      final live = possible.take(limit + 1).toSet();
      if (live.length > limit) return;
      _live = live;
      if (!_running) _run();
    } catch (e) {
      appLog.w('wikt', 'look-ahead failed: ${e.runtimeType}');
    }
  }

  Future<void> _run() async {
    _running = true;
    try {
      while (!_stopped) {
        // always against the latest list: a word a later clue rules out is
        // not asked for
        final next = _live.where((w) => !_done.contains(w)).toList();
        if (next.isEmpty) break;
        final word = next[_rng.nextInt(next.length)];
        _done.add(word);
        try {
          final info = await _wikt.lookup(word, lang, section, ahead: true);
          if (info == null || _stopped) continue;
          // a form of another word ("plural of gove"): its root too, now
          for (final r in rootsOf(info, word).take(3)) {
            if (_stopped) break;
            try {
              await _wikt.lookup(r, lang, section, ahead: true);
            } catch (e) {
              appLog.w('wikt', 'root look-ahead failed: ${e.runtimeType}');
            }
          }
        } catch (e) {
          appLog.w('wikt', 'look-ahead failed: ${e.runtimeType}');
        }
      }
    } finally {
      _running = false;
    }
  }

  /// The game is over: stops the look-ahead and makes sure [answer] (and its
  /// root words) are being looked up. Asking again for a word already looked
  /// up costs nothing.
  /// A root in [without] (an answer of another board, still hidden) is left
  /// out.
  void finish(String answer, {Set<String> without = const {}}) {
    _stopped = true;
    if (!prefetchDefinitions) return;
    _wikt.prefetch(answer, lang, section, without: without);
  }

  /// Stops without looking anything more up (a game left, or restarted).
  void stop() => _stopped = true;
}
