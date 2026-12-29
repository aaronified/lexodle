import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import 'main.dart';

/// The sounds of the app: tiles turning, a word refused, a hint, a game won or
/// lost, an achievement and the crack of a heart in lockdown (where they come
/// from: assets/sounds/SOURCES.md). They play only when the player has not
/// turned sound off, and a failure to play (no audio device, a test) is
/// ignored: a game never depends on a sound.
class Sounds {
  const Sounds._();

  /// Whether sounds can be played at all. Tests turn it off: there is no audio
  /// in them, and a player left running would hold a test open.
  static bool enabled = true;

  /// Told the name of each sound asked for while sound is on, whether or not
  /// it can be played: for tests.
  @visibleForTesting
  static void Function(String name)? onPlay;

  /// The players, taken in turn, so one sound does not cut off another.
  static const _voices = 5;
  static final _players = <(AudioPlayer, Future<void>)>[];
  static var _turn = 0;
  static var _tile = 0;

  /// A tile turning over; the three recordings are taken in turn.
  static void tile() => _play('tile${_tile++ % 3 + 1}', .8);

  static String? _last;
  static final _since = Stopwatch()..start();

  /// A tile of a chosen look taking or losing a colour (see `TileLook.sound`).
  /// The same one asked again at once (four boards turning together) is one.
  static void tileChange(String name) {
    if (name == _last && _since.elapsedMilliseconds < 12) return;
    _last = name;
    _since.reset();
    _play(name);
  }

  /// A word that is not accepted.
  static void reject() => _play('reject');

  /// A hint bought, or a board of a quartet or relay race solved.
  static void hint() => _play('hint');

  static void won() => _play('won');

  static void lost() => _play('lost', .6);

  /// An achievement earned.
  static void earned() => _play('earned');

  /// A heart breaking.
  static void crack() => _play('crack');

  static void _play(String name, [double volume = 1]) {
    if (!appState.sound) return;
    onPlay?.call(name);
    if (!enabled) return;
    try {
      final (p, ready) = _voice();
      unawaited(
        ready
            .then<void>((_) => p.stop())
            .then<void>(
              (_) => p.play(AssetSource('sounds/$name.wav'), volume: volume),
            )
            // silent on purpose: a sound failing must never bother play, and this runs on every tap
            .catchError((_) {}),
      );
    } catch (_) {
      // silent on purpose: a sound failing must never bother play, and this runs on every tap
    }
  }

  /// The next player, made when first needed. It mixes with what else is
  /// playing: a tile must not stop the player's music.
  static (AudioPlayer, Future<void>) _voice() {
    if (_players.length < _voices) {
      final p = AudioPlayer();
      final ready = p
          .setReleaseMode(ReleaseMode.stop)
          .then<void>(
            (_) => p.setAudioContext(
              AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers)
                  .build(),
            ),
          )
          // (a platform with no audio context to set plays all the same)
          .catchError((_) {});
      _players.add((p, ready));
      return _players.last;
    }
    return _players[_turn++ % _voices];
  }
}
