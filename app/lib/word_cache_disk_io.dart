import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'word_cache.dart';

/// The phone's own files (`files/wiktionary-cache` on Android), not the cache
/// folder the system empties when it likes: an entry is meant to stay its
/// seven days.
WordCacheStorage? defaultWordCacheStorage() => DirectoryWordCacheStorage(
  () async => Directory(
    '${(await getApplicationSupportDirectory()).path}/wiktionary-cache',
  ),
);

/// The cache as a folder of files. A file is written under a temporary name
/// and then renamed, so a crash mid-write never leaves half an entry.
class DirectoryWordCacheStorage implements WordCacheStorage {
  DirectoryWordCacheStorage(this._locate);

  final Future<Directory> Function() _locate;
  Future<Directory>? _dir;
  Future<Directory> get _folder => _dir ??= _locate();

  @override
  Future<List<String>> list() async {
    final d = await _folder;
    if (!await d.exists()) return const [];
    return [
      await for (final f in d.list(followLinks: false))
        if (f is File) f.uri.pathSegments.last,
    ];
  }

  @override
  Future<String?> read(String name) async {
    final f = File('${(await _folder).path}/$name');
    return await f.exists() ? f.readAsString() : null;
  }

  @override
  Future<void> write(String name, String text) async {
    final d = await _folder;
    await d.create(recursive: true);
    final tmp = File('${d.path}/$name.tmp');
    await tmp.writeAsString(text, flush: true);
    await tmp.rename('${d.path}/$name');
  }

  @override
  Future<void> delete(String name) async {
    final f = File('${(await _folder).path}/$name');
    if (await f.exists()) await f.delete();
  }

  @override
  Future<void> clear() async {
    final d = await _folder;
    if (await d.exists()) await d.delete(recursive: true);
  }
}
