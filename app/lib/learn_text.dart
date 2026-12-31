import 'modes.dart' show GameMode;
import 'l10n/tr.dart';

/// The noun of [mode] as the messages select on it.
String thingKey(GameMode mode) => switch (mode) {
  GameMode.equations => 'equation',
  GameMode.themed => 'place',
  _ => 'word',
};

/// '3 words', '1 equation', '12 places': [n] of what [mode] guesses.
String countOf(GameMode mode, int n) => tr.learnCount(thingKey(mode), n, '$n');
