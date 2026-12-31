import 'package:flutter/services.dart';

import 'app_log.dart';
import 'logic.dart';
import 'precomputed.dart' show openingFileName;

/// An analysis already at hand (bundled or fetched), offered to
/// [analyseGuesses] as if it had been kept on a disk.
class HeldOpening implements OpeningDisk {
  HeldOpening(this.key, this.bytes);
  final String key;
  final Uint8List bytes;

  @override
  Uint8List? read(String k) => k == key ? bytes : null;

  @override
  void write(String k, Uint8List b) {}
}

/// Where an opening that ships with the app is: the 8-tile equations as they
/// are now, and as they were from 29 to 31 December 2026, slow to score on the
/// device (see docs/wiki/Developing.md, which says how to make them again).
/// Each is named by its content key, so a changed list finds no file and is
/// scored.
String bundledOpeningAsset(String key) =>
    'assets/openings/${openingFileName(key)}.bin';

/// The bundled analysis of these words, or null when there is none.
Future<HeldOpening?> bundledOpening(
  List<String> eligible,
  List<String> guesses,
  Map<String, int>? weights,
  bool blind,
) async {
  // only the equations have one: no other list pays for looking
  if (blind || weights != null || eligible.isEmpty) return null;
  if (guesses.length * eligible.length < openingCells) return null;
  if (!eligible.first.contains('=')) return null;
  try {
    final key = openingKeyOf(eligible, guesses, weights, blind);
    final asset = bundledOpeningAsset(key);
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    if (!manifest.listAssets().contains(asset)) return null;
    final data = await rootBundle.load(asset);
    return HeldOpening(
      key,
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
  } catch (e) {
    appLog.w('opening', 'no bundled opening: ${e.runtimeType}');
    return null;
  }
}
