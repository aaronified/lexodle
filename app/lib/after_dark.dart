import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_log.dart';
import 'sync.dart';
import 'tiles/supporter.dart' show playStore;

/// How switching after dark on ended.
enum DarkAsked { on, notAdult, notShared, otherAccount, failed }

/// Whether the player switched after dark on: the words for adults
/// (WordPack.afterDark). It is off until Lexodle's server has checked with
/// Google that the account signed in is of someone of 18 or over, and is of
/// that account alone: signed out, it is locked. Nothing here holds an age.
class AfterDark extends ChangeNotifier {
  AfterDark(this._sync);

  final Sync _sync;
  static const _key = 'afterDark';
  SharedPreferences? _prefs;

  /// The account it was switched on for, and one that switched it off while
  /// the server could not be told.
  String? _on, _off;

  /// The account that was asked about since the app started.
  String? _asked;

  /// Whether its words may be shown and played now.
  bool get open => !playStore && _on != null && _on == _sync.account;

  Future<void> start() async {
    if (playStore) return;
    try {
      _prefs = await SharedPreferences.getInstance();
      final raw = _prefs?.getString(_key);
      if (raw != null) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        _on = j['on'] as String?;
        _off = j['off'] as String?;
      }
    } catch (e) {
      appLog.w('dark', 'what was kept could not be read: ${e.runtimeType}');
    }
    _sync.addListener(_synced);
    _synced();
  }

  void _keep(String? on, {String? off}) {
    final was = open;
    _on = on;
    _off = off;
    try {
      unawaited(
        on == null && off == null
            ? _prefs?.remove(_key)
            : _prefs?.setString(_key, jsonEncode({'on': ?on, 'off': ?off})),
      );
    } catch (e) {
      appLog.w('dark', 'could not be kept: ${e.runtimeType}');
    }
    if (was != open) notifyListeners();
  }

  String? _shown;

  void _synced() {
    final account = _sync.account;
    if (account == _shown) return;
    _shown = account;
    // (signed out for good, or someone else: it is not theirs)
    if (account == null ? !_sync.joined : _on != null && _on != account) {
      _keep(null, off: _off);
    }
    notifyListeners();
    unawaited(_look());
  }

  /// Once a start: tells the server of a switch-off it missed, and hears of one
  /// made on another device.
  Future<void> _look() async {
    final account = _sync.account;
    if (account == null || account == _asked) return;
    try {
      if (_off == account) {
        await _sync.ask('DELETE', 'adult');
        _asked = account;
        if (_off == account) _keep(_on);
      } else if (_on == account) {
        final a = await _sync.ask('GET', 'adult');
        _asked = account;
        if (a['adult'] != true && _on == account) _keep(null);
      }
    } catch (e) {
      appLog.w('dark', 'the server was not asked: ${e.runtimeType}');
    }
  }

  /// Whether the server knows already that this account may have it (it was
  /// switched on on another device): then it is on here too, and Google is not
  /// asked again.
  Future<bool> known() async {
    final account = _sync.account;
    if (account == null || _off == account) return false;
    try {
      final a = await _sync.ask('GET', 'adult');
      if (a['adult'] != true || _sync.account != account) return false;
      _asked = account;
      _keep(account);
      return true;
    } catch (e) {
      appLog.w('dark', 'the server was not asked: ${e.runtimeType}');
      return false;
    }
  }

  /// Has the server check with Google, by the [token] the player allowed.
  Future<DarkAsked> check(String token) async {
    final account = _sync.account;
    try {
      final a = await _sync.ask('POST', 'adult', body: {'accessToken': token});
      if (account == null || _sync.account != account) return DarkAsked.failed;
      _asked = account;
      if (a['adult'] != true) {
        _keep(null);
        return DarkAsked.notAdult;
      }
      _keep(account);
      return DarkAsked.on;
    } on ServerRefused catch (e) {
      appLog.w('dark', 'refused: ${e.status} ${e.code}');
      return switch (e.code) {
        'age_not_shared' => DarkAsked.notShared,
        'other_account' => DarkAsked.otherAccount,
        _ => DarkAsked.failed,
      };
    } catch (e) {
      appLog.w('dark', 'could not check: ${e.runtimeType}');
      return DarkAsked.failed;
    }
  }

  /// Switches it off, here at once; the server forgets it too, now or at the
  /// next start with a connection.
  Future<void> switchOff() async {
    final account = _on;
    _keep(null, off: account);
    if (account == null) return;
    _asked = null;
    await _look();
  }

  @override
  void dispose() {
    _sync.removeListener(_synced);
    super.dispose();
  }
}
