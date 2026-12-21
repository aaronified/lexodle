import 'dart:async';
import 'dart:convert';

import 'app_log.dart';
import 'wiktionary.dart' show WordInfo;

/// Where the cache of Wiktionary entries is kept: a flat folder of small text
/// files, by name. Narrow enough that tests fake it (see [MemoryWordCacheStorage]).
abstract interface class WordCacheStorage {
  /// The names of every file kept.
  Future<List<String>> list();
  Future<String?> read(String name);
  Future<void> write(String name, String text);
  Future<void> delete(String name);

  /// Deletes every file kept.
  Future<void> clear();
}

/// A storage held in memory, for the tests.
class MemoryWordCacheStorage implements WordCacheStorage {
  final files = <String, String>{};

  @override
  Future<List<String>> list() async => files.keys.toList();
  @override
  Future<String?> read(String name) async => files[name];
  @override
  Future<void> write(String name, String text) async => files[name] = text;
  @override
  Future<void> delete(String name) async => files.remove(name);
  @override
  Future<void> clear() async => files.clear();
}

/// The Wiktionary entries fetched lately, kept on the device for [maxAge]
/// (seven days) after they were fetched, so the end screen and the history
/// show a meaning again without a lookup, offline too. An older one is
/// deleted, and the next lookup fetches it again.
///
/// It is derived data: it is not in a backup and counts for nothing; deleting
/// it only means fetching again. Only entries found are kept (a word with no
/// entry is asked again next time, in case one was added), at most [cap] of
/// them, the oldest fetched going first.
///
/// One file per entry, named `<fetched ms>_<key>.json`, the key (edition host,
/// language and word, as the memory cache has it) in base64url, so the folder
/// listing alone says what is kept and since when. The file is the entry's
/// JSON as a saved word keeps it ([WordInfo.toJson]).
///
/// Nothing here throws: a storage that fails is logged (its error's type only,
/// never a word or a path) and the lookup goes to the network as before.
class WordCache {
  WordCache(
    this.storage, {
    DateTime Function()? now,
    this.maxAge = const Duration(days: 7),
    this.cap = 1500,
  }) : now = now ?? DateTime.now;

  final WordCacheStorage storage;

  /// The clock the age of an entry is measured by; tests fake it.
  final DateTime Function() now;
  final Duration maxAge;
  final int cap;

  /// What is kept, by key: the file name and when it was fetched. Read from the
  /// listing once, at the first use.
  final _index = <String, ({String name, DateTime fetched})>{};
  Future<void>? _ready;

  /// The number of entries kept (after the first use).
  int get length => _index.length;

  static const _ext = '.json';

  /// The longest file name written (a longer key is not kept).
  static const _maxName = 200;

  static String _nameOf(String key, DateTime fetched) =>
      '${fetched.millisecondsSinceEpoch}_'
      '${base64Url.encode(utf8.encode(key)).replaceAll('=', '')}$_ext';

  /// The key and the time of a file name, or null for one that is not an entry.
  static (String, DateTime)? _parse(String name) {
    if (!name.endsWith(_ext)) return null;
    final cut = name.indexOf('_');
    if (cut <= 0) return null;
    final ms = int.tryParse(name.substring(0, cut));
    if (ms == null) return null;
    var b64 = name.substring(cut + 1, name.length - _ext.length);
    b64 = b64.padRight((b64.length + 3) ~/ 4 * 4, '=');
    try {
      final key = utf8.decode(base64Url.decode(b64));
      return (key, DateTime.fromMillisecondsSinceEpoch(ms));
    } catch (_) {
      return null;
    }
  }

  /// Whether an entry fetched at [fetched] is too old. One from more than a day
  /// ahead (the clock was set back) is too old as well, so it cannot stay.
  bool _expired(DateTime fetched) {
    final age = now().difference(fetched);
    return age >= maxAge || age < const Duration(days: -1);
  }

  /// Reads the listing, and deletes what has expired, what is not an entry and
  /// what is over the cap. Done once; [get] and [put] wait for it.
  Future<void> prune() => _ready ??= _load();

  Future<void> _load() async {
    List<String> names;
    try {
      names = await storage.list();
    } catch (e) {
      appLog.w('wikt-cache', 'could not list: ${e.runtimeType}');
      return;
    }
    var dropped = 0;
    for (final name in names) {
      final p = _parse(name);
      if (p == null || _expired(p.$2)) {
        dropped++;
        await _delete(name);
        continue;
      }
      final (key, fetched) = p;
      final had = _index[key];
      if (had != null) {
        // two files for one key: the newer stays
        dropped++;
        if (had.fetched.isAfter(fetched)) {
          await _delete(name);
          continue;
        }
        await _delete(had.name);
      }
      _index[key] = (name: name, fetched: fetched);
    }
    dropped += await _trim();
    if (dropped > 0) {
      appLog.i('wikt-cache', '$dropped dropped, ${_index.length} kept');
    }
  }

  Future<void> _delete(String name) async {
    try {
      await storage.delete(name);
    } catch (e) {
      appLog.w('wikt-cache', 'could not delete: ${e.runtimeType}');
    }
  }

  /// Drops the oldest fetched entries over the cap; how many went.
  Future<int> _trim() async {
    if (_index.length <= cap) return 0;
    final byAge = _index.entries.toList()
      ..sort((a, b) => a.value.fetched.compareTo(b.value.fetched));
    final over = byAge.take(_index.length - cap).toList();
    for (final e in over) {
      _index.remove(e.key);
      await _delete(e.value.name);
    }
    return over.length;
  }

  /// The entry kept for [key], if it is younger than [maxAge]; an expired or
  /// unreadable one is deleted. Never throws.
  Future<WordInfo?> get(String key) async {
    try {
      await prune();
      final e = _index[key];
      if (e == null) return null;
      if (_expired(e.fetched)) {
        _index.remove(key);
        await _delete(e.name);
        return null;
      }
      String? text;
      try {
        text = await storage.read(e.name);
      } catch (err) {
        appLog.w('wikt-cache', 'could not read: ${err.runtimeType}');
        return null;
      }
      if (text == null) {
        _index.remove(key);
        return null;
      }
      try {
        final j = jsonDecode(text);
        return WordInfo.fromJson((j as Map).cast<String, dynamic>());
      } catch (err) {
        // a broken file is dropped, and the word fetched again
        appLog.w(
          'wikt-cache',
          'a corrupt entry was dropped: ${err.runtimeType}',
        );
        if (identical(_index[key], e)) _index.remove(key);
        await _delete(e.name);
        return null;
      }
    } catch (err) {
      appLog.w('wikt-cache', 'get failed: ${err.runtimeType}');
      return null;
    }
  }

  /// Keeps [info] for [key], fetched now, in place of what was kept for it.
  /// Never throws.
  Future<void> put(String key, WordInfo info) async {
    try {
      await prune();
      final fetched = now();
      final name = _nameOf(key, fetched);
      if (name.length > _maxName) return;
      final String text;
      try {
        text = jsonEncode(info.toJson());
      } catch (e) {
        appLog.w('wikt-cache', 'could not encode: ${e.runtimeType}');
        return;
      }
      try {
        await storage.write(name, text);
      } catch (e) {
        appLog.w('wikt-cache', 'could not write: ${e.runtimeType}');
        return;
      }
      final old = _index[key];
      _index[key] = (name: name, fetched: fetched);
      if (old != null && old.name != name) await _delete(old.name);
      await _trim();
    } catch (e) {
      appLog.w('wikt-cache', 'put failed: ${e.runtimeType}');
    }
  }

  /// Deletes every entry kept. Never throws.
  Future<void> clear() async {
    _index.clear();
    try {
      await storage.clear();
    } catch (e) {
      appLog.w('wikt-cache', 'could not clear: ${e.runtimeType}');
    }
  }
}
