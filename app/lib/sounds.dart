import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import 'app_log.dart';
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
  static void tile() => _play('tile${_tile++ % 3 + 1}');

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

  static void lost() => _play('lost');

  /// An achievement earned.
  static void earned() => _play('earned');

  /// A heart breaking.
  static void crack() => _play('crack');

  /// How loud a sound is played: the plain tile and a loss a little softer.
  static double _volumeOf(String name) => switch (name) {
    'tile1' || 'tile2' || 'tile3' => .8,
    'lost' => .6,
    _ => 1,
  };

  static void _play(String name) {
    if (!appState.sound) return;
    onPlay?.call(name);
    if (!enabled) return;
    if (_pooled) {
      _playHeld(name);
      return;
    }
    try {
      final (p, ready) = _voice();
      unawaited(
        ready
            .then<void>((_) => p.stop())
            .then<void>(
              (_) => p.play(
                AssetSource('sounds/$name.wav'),
                volume: _volumeOf(name),
              ),
            )
            // silent on purpose: a sound failing must never bother play, and this runs on every tap
            .catchError((_) {}),
      );
    } catch (_) {
      // silent on purpose: a sound failing must never bother play, and this runs on every tap
    }
  }

  /// A player that does not ask where it is in its sound: by itself one asks
  /// at every frame while it plays, on the thread that draws the tiles.
  static AudioPlayer _player() => AudioPlayer()..positionUpdater = null;

  static AudioContext get _mix =>
      AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build();

  /// On Android a sound is loaded once and kept in memory, on players of its
  /// own (the platform's SoundPool), so playing it is a word to the system.
  /// Handing a player another file means a new media player each time, and that
  /// work is done on the thread that draws: a frame lost with every tile.
  static bool get _pooled =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// The players of the sounds held, the one longest unused first. Each comes
  /// with whether it could be given its sound.
  static final _held = <String, List<(AudioPlayer, Future<bool>)>>{};

  /// How many sounds are held at most, and on how many players each: a sound
  /// may begin again while it is still heard.
  static const _heldMost = 16;
  static const _each = 3;

  /// Loads the sounds of a game ahead of their first use, [tiles] of its rows
  /// first, one after the other once the game's screen has come in.
  static Future<void> hold(List<String> tiles) async {
    if (!enabled || !_pooled || !appState.sound) return;
    try {
      await Future<void>.delayed(const Duration(milliseconds: 600));
      for (final name in [...tiles, 'reject', 'hint', 'won', 'lost']) {
        for (final (_, ready) in _playersOf(name)) {
          await ready;
        }
      }
    } catch (e) {
      appLog.w('sounds', 'could not load a sound: ${e.runtimeType}');
    }
  }

  static List<(AudioPlayer, Future<bool>)> _playersOf(String name) {
    final had = _held.remove(name);
    if (had != null) return _held[name] = had;
    while (_held.length >= _heldMost) {
      _drop(_held.remove(_held.keys.first)!);
    }
    // the first loads the sound, and the others are given it only once it is in
    // memory: one given a sound that another is still loading is never told
    // which it is, and stays silent
    final first = _load(name);
    return _held[name] = [
      first,
      for (var i = 1; i < _each; i++) _load(name, after: first.$2),
    ];
  }

  /// Gives back the players of a sound, each once it has done loading: one
  /// taken away in mid-load would leave the sound unusable.
  static void _drop(List<(AudioPlayer, Future<bool>)> players) {
    for (final (p, ready) in players) {
      unawaited(
        ready
            .then<void>((_) => p.dispose())
            // silent on purpose: a player that is not there costs nothing
            .catchError((_) {}),
      );
    }
  }

  static (AudioPlayer, Future<bool>) _load(String name, {Future<bool>? after}) {
    final p = _player();
    Future<bool> ready() async {
      try {
        if (after != null && !await after) return false;
        await p.setReleaseMode(ReleaseMode.stop);
        await p.setPlayerMode(PlayerMode.lowLatency);
        await p.setAudioContext(_mix);
        await p.setVolume(_volumeOf(name));
        await p.setSource(AssetSource('sounds/$name.wav'));
        return true;
      } catch (e) {
        // (loaded again the next time it is asked for)
        if (_held[name]?.any((h) => identical(h.$1, p)) ?? false) {
          _drop(_held.remove(name)!);
        }
        appLog.w('sounds', 'could not load a sound: ${e.runtimeType}');
        return false;
      }
    }

    return (p, ready());
  }

  static void _playHeld(String name) {
    try {
      final all = _playersOf(name);
      final (p, ready) = all.removeAt(0);
      all.add((p, ready));
      unawaited(
        ready
            .then<void>((loaded) async {
              if (!loaded) return;
              await p.stop();
              await p.resume();
            })
            // silent on purpose: a sound failing must never bother play
            .catchError((_) {}),
      );
    } catch (_) {
      // silent on purpose: a sound failing must never bother play
    }
  }

  /// Gives back every sound held, for a test to begin with none.
  @visibleForTesting
  static void release() {
    final all = _held.values.toList();
    _held.clear();
    all.forEach(_drop);
  }

  /// The next player, made when first needed. It mixes with what else is
  /// playing: a tile must not stop the player's music.
  static (AudioPlayer, Future<void>) _voice() {
    if (_players.length < _voices) {
      final p = _player();
      final ready = p
          .setReleaseMode(ReleaseMode.stop)
          .then<void>((_) => p.setAudioContext(_mix))
          // (a platform with no audio context to set plays all the same)
          .catchError((_) {});
      _players.add((p, ready));
      return _players.last;
    }
    return _players[_turn++ % _voices];
  }
}
