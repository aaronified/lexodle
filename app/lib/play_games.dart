import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_log.dart';
import 'play_games_ids.dart';
import 'store.dart';

/// Google Play Games, on Android: the achievements of a player who signed in
/// are unlocked there too. Each of ours is one there, unlocked with its first
/// medal, in any language: Play Games takes 400 at most, so the other medals are
/// Lexodle's alone. Only Google's own library is used (see MainActivity.kt).
///
/// It is started only for a player who connected it with the button that signs
/// in: from then on Google's library signs in by itself each time the app opens.
class PlayGames extends ChangeNotifier {
  PlayGames(this.state, {this.ids = playGamesIds});

  final AppState state;

  /// Our IDs and theirs (a test gives its own).
  final Map<String, String> ids;

  static const _channel = MethodChannel('io.github.aaronified.lexodle/google');
  static const _on = 'playGames', _sentKey = 'playGamesSent';

  SharedPreferences? _prefs;
  Timer? _timer;
  var _connected = false;
  final _sent = <String>{};

  bool get offered =>
      ids.isNotEmpty &&
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android;

  bool get connected => _connected;

  /// How many of the achievements are unlocked there.
  int get unlocked => _sent.length;

  /// Goes on where the last run left off, for a player who connected it.
  Future<void> start() async {
    if (!offered) return;
    try {
      final p = _prefs = await SharedPreferences.getInstance();
      if (p.getBool(_on) != true) return;
      _sent.addAll(p.getStringList(_sentKey) ?? const []);
      await _begin('playStart');
    } catch (e) {
      appLog.w('play', 'could not start: ${e.runtimeType}');
    }
  }

  /// Signs in to Play Games, as part of the tap that signs in to Lexodle. The
  /// first time Google may ask the player to make a profile there; saying no
  /// changes nothing else.
  Future<void> connect() async {
    if (!offered) return;
    try {
      final p = _prefs ??= await SharedPreferences.getInstance();
      if (await _begin('playConnect')) await p.setBool(_on, true);
    } catch (e) {
      appLog.w('play', 'could not connect: ${e.runtimeType}');
    }
  }

  Future<bool> _begin(String how) async {
    _connected = await _channel.invokeMethod<bool>(how) ?? false;
    appLog.i('play', _connected ? 'connected' : 'not connected');
    state.removeListener(_later);
    if (_connected) {
      state.addListener(_later);
      await _send();
    }
    notifyListeners();
    return _connected;
  }

  /// Sends nothing more. Google's library has no signing out: that is in
  /// Google's own settings.
  Future<void> stop() async {
    _timer?.cancel();
    state.removeListener(_later);
    _connected = false;
    _sent.clear();
    notifyListeners();
    try {
      await _prefs?.remove(_on);
      await _prefs?.remove(_sentKey);
    } catch (e) {
      appLog.w('play', 'could not stop: ${e.runtimeType}');
    }
  }

  /// Opens the achievements in Play Games.
  Future<void> show() async {
    try {
      await _channel.invokeMethod<bool>('playShow');
    } catch (e) {
      appLog.w('play', 'could not open: ${e.runtimeType}');
    }
  }

  void _later() {
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 3), _send);
  }

  /// The achievements with a medal, in any language.
  Set<String> get _earned {
    final (global, byLang) = state.achievementsKept;
    return {
      for (final m in [global, ...byLang.values])
        for (final e in m.entries)
          if (e.value.times > 0) e.key,
    };
  }

  Future<void> _send() async {
    try {
      final fresh = [
        for (final id in _earned)
          if (ids.containsKey(id) && !_sent.contains(id)) id,
      ];
      if (fresh.isEmpty || !_connected) return;
      // (Google's library keeps them until there is a connection)
      await _channel.invokeMethod<void>('playUnlock', {
        'ids': [for (final id in fresh) ids[id]],
      });
      _sent.addAll(fresh);
      await _prefs?.setStringList(_sentKey, [..._sent]);
      notifyListeners();
    } catch (e) {
      appLog.w('play', 'could not unlock: ${e.runtimeType}');
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    state.removeListener(_later);
    super.dispose();
  }
}
