import 'custom_mode.dart';
import 'modes.dart';
import 'packs.dart';
import 'words.dart';

/// The words of a custom mode: those that can be guessed, as a bank, and those
/// that can be the answer, each of which can be guessed too.
class CustomWords {
  CustomWords(this.bank) : _from = bank;
  CustomWords._(this.bank, this._from);

  /// The words of the packs of [mode] in [lang]. It throws [PackClosed] for a
  /// pack that this player may not play.
  static Future<CustomWords> load(Language lang, CustomMode mode) async {
    Set<WordPack> packs(List<String> ids) => {
      for (final id in ids) ?WordPack.byId(id),
    };
    return CustomWords(
      await packBank(
        lang,
        guesses: packs(mode.guesses),
        targets: packs(mode.targets),
      ),
    );
  }

  /// Whether this version has every pack of [mode], and this player may play
  /// them in [lang].
  static bool knows(CustomMode mode, String lang) => [
    ...mode.guesses,
    ...mode.targets,
  ].every((id) => WordPack.offered(lang).any((p) => p.id == id));

  /// Every word that can be guessed.
  final WordBank bank;

  /// The bank the answers come from: [bank] before [withWords].
  final WordBank _from;

  /// These words, with [more] that can be guessed.
  CustomWords withWords(Iterable<String> more) =>
      CustomWords._(more.fold(bank, (b, w) => b.withWord(w)), _from);

  /// The words that can be the answer at [length], with the chance of each
  /// under [draw].
  ({List<String> words, List<int> weights}) answers(int length, Draw draw) {
    final all = _from.answers(length), chance = _from.drawWeights(length, draw);
    final on = [
      for (var i = 0; i < all.length; i++)
        if (chance[i] > 0) i,
    ];
    return (
      words: [for (final i in on) all[i]],
      weights: [for (final i in on) chance[i]],
    );
  }

  final _counts = <int, int>{};

  /// How many words can be the answer at [length].
  int count(int length) =>
      _counts[length] ??= answers(length, Draw.equal).words.length;
}

/// The packs of [ids] that can be chosen in [lang], or the normal words when
/// none can.
List<String> packsIn(String lang, List<String> ids) {
  final on = [
    for (final p in WordPack.offered(lang))
      if (ids.contains(p.id)) p.id,
  ];
  return on.isEmpty ? [WordPack.normal.id] : on;
}
