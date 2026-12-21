import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lexodle/wiktionary.dart';
import 'package:lexodle/word_cache.dart';
import 'package:lexodle/word_cache_disk_io.dart';

/// A storage whose every call fails, like a full or missing disk.
class _BrokenStorage implements WordCacheStorage {
  @override
  Future<List<String>> list() async => throw const FileSystemException();
  @override
  Future<String?> read(String name) async => throw const FileSystemException();
  @override
  Future<void> write(String name, String text) async =>
      throw const FileSystemException();
  @override
  Future<void> delete(String name) async => throw const FileSystemException();
  @override
  Future<void> clear() async => throw const FileSystemException();
}

void main() {
  final html = File('test/fixtures/fr-maison.html').readAsStringSync();
  var clock = DateTime(2026, 12, 1, 12);
  late MemoryWordCacheStorage disk;

  WordCache cache({int cap = 1500}) =>
      WordCache(disk, now: () => clock, cap: cap);

  /// A fake Wiktionary where every page but [missing] has a French section;
  /// [fail] makes every request fail. Logs the pages asked for.
  (Wiktionary, List<String>) fake({
    Set<String> missing = const {},
    bool fail = false,
  }) {
    final log = <String>[];
    final client = MockClient((req) async {
      final q = req.url.queryParameters;
      log.add('${q['page']}:${q['prop']}');
      if (fail) return http.Response('nope', 500);
      final page = q['page']!;
      if (page.startsWith(RegExp('[A-Z]')) || missing.contains(page)) {
        return http.Response('{"error":{"code":"missingtitle"}}', 200);
      }
      return http.Response(
        q['prop'] == 'sections'
            ? '{"parse":{"sections":[{"line":"French","toclevel":1,'
                  '"index":"1"}]}}'
            : '{"parse":{"text":${jsonEncode(html)}}}',
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    return (Wiktionary(client: client), log);
  }

  /// A Wiktionary whose network must not be touched.
  Wiktionary offline(List<String> log) => Wiktionary(
    client: MockClient((req) async {
      log.add(req.url.toString());
      throw const SocketException('offline');
    }),
  );

  /// Lets the write that follows a lookup finish.
  Future<void> settle() => Future<void>.delayed(Duration.zero);

  setUp(() {
    Wiktionary.reset();
    clock = DateTime(2026, 12, 1, 12);
    disk = MemoryWordCacheStorage();
    Wiktionary.store = cache();
  });

  tearDown(() {
    Wiktionary.reset();
    Wiktionary.store = null;
  });

  test('a lookup is stored, and served after a restart offline', () async {
    final (w, log) = fake();
    final info = await w.lookup('maison', 'en', 'French');
    await settle();
    expect(info, isNotNull);
    expect(log, isNotEmpty);
    expect(disk.files, hasLength(1));
    final stored = jsonDecode(disk.files.values.single) as Map;
    expect(stored['blocks'], isNotEmpty);

    // a restart: the memory cache is gone, the cache is read from the disk
    Wiktionary.reset();
    Wiktionary.store = cache();
    final net = <String>[];
    final again = await offline(net).lookup('maison', 'en', 'French');
    expect(net, isEmpty, reason: 'served from the device');
    expect(again!.blocks.first.pos, info!.blocks.first.pos);
    expect(again.url, info.url);
    expect(again.blocks.first.definitions, info.blocks.first.definitions);
  });

  test('another edition or language is another entry', () async {
    final (w, _) = fake();
    await w.lookup('maison', 'en', 'French');
    await settle();
    Wiktionary.reset();
    final net = <String>[];
    await expectLater(
      offline(net).lookup('maison', 'fr', 'French'),
      throwsA(anything),
    );
    expect(net, isNotEmpty);
  });

  test('an entry older than 7 days is deleted and fetched again', () async {
    final (w, log) = fake();
    await w.lookup('maison', 'en', 'French');
    await settle();
    final first = disk.files.keys.single;

    // six days on: still served
    clock = clock.add(const Duration(days: 6, hours: 23));
    Wiktionary.reset();
    Wiktionary.store = cache();
    final net = <String>[];
    expect(await offline(net).lookup('maison', 'en', 'French'), isNotNull);
    expect(net, isEmpty);

    // seven days on: the start deletes it
    clock = clock.add(const Duration(hours: 1));
    Wiktionary.reset();
    Wiktionary.store = cache();
    await Wiktionary.store!.prune();
    expect(disk.files, isEmpty);

    // and the next lookup fetches it again, and keeps the new copy
    final requests = log.length;
    expect(await w.lookup('maison', 'en', 'French'), isNotNull);
    await settle();
    expect(log.length, greaterThan(requests));
    expect(disk.files, hasLength(1));
    expect(disk.files.keys.single, isNot(first));
  });

  test('an entry that expires while the app runs is deleted on read', () async {
    final (w, log) = fake();
    await w.lookup('maison', 'en', 'French');
    await settle();
    Wiktionary.reset(); // the memory cache only; the same store stays
    clock = clock.add(const Duration(days: 8));
    final requests = log.length;
    expect(await w.lookup('maison', 'en', 'French'), isNotNull);
    expect(log.length, greaterThan(requests), reason: 'fetched again');
    await settle();
    expect(disk.files, hasLength(1));
  });

  test('a corrupt entry is dropped and the word fetched again', () async {
    final (w, log) = fake();
    await w.lookup('maison', 'en', 'French');
    await settle();
    final name = disk.files.keys.single;
    disk.files[name] = '{"blocks": [tru';
    // a file that is not an entry at all goes too
    disk.files['junk.txt'] = 'x';
    Wiktionary.reset();
    Wiktionary.store = cache();
    final requests = log.length;
    final info = await w.lookup('maison', 'en', 'French');
    expect(info, isNotNull);
    expect(log.length, greaterThan(requests));
    await settle();
    expect(disk.files.containsKey('junk.txt'), isFalse);
    expect(disk.files, hasLength(1));
    expect(() => jsonDecode(disk.files.values.single), returnsNormally);
  });

  test('no entry and a failure are never stored', () async {
    final (w, _) = fake(missing: {'zzzq'});
    expect(await w.lookup('zzzq', 'en', 'French'), isNull);
    final (bad, _) = fake(fail: true);
    await expectLater(bad.lookup('maisonx', 'en', 'French'), throwsA(anything));
    await settle();
    expect(disk.files, isEmpty);
    expect(Wiktionary.store!.length, 0);
  });

  test('at most cap entries: the oldest fetched go first', () async {
    Wiktionary.store = cache(cap: 3);
    final (w, _) = fake();
    for (final word in ['ma', 'mb', 'mc', 'md', 'me']) {
      clock = clock.add(const Duration(minutes: 1));
      await w.lookup(word, 'en', 'French');
      await settle();
    }
    expect(disk.files, hasLength(3));
    Wiktionary.reset();
    Wiktionary.store = cache(cap: 3);
    final net = <String>[];
    final o = offline(net);
    for (final word in ['mc', 'md', 'me']) {
      expect(await o.lookup(word, 'en', 'French'), isNotNull);
    }
    expect(net, isEmpty);
    await expectLater(o.lookup('ma', 'en', 'French'), throwsA(anything));
  });

  test('a prefetch of a form stores the root word too', () async {
    const page =
        '<div class="mw-parser-output"><div class="mw-heading mw-heading2">'
        '<h2 id="English">English</h2></div><div class="mw-heading '
        'mw-heading3"><h3 id="Noun">Noun</h3></div><ol><li>plural of '
        'dekeZ</li></ol></div>';
    final client = MockClient((req) async {
      final q = req.url.queryParameters;
      return http.Response(
        q['prop'] == 'sections'
            ? '{"parse":{"sections":[{"line":"English","toclevel":1,'
                  '"index":"1"}]}}'
            : '{"parse":{"text":${jsonEncode(page)}}}',
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    Wiktionary(client: client).prefetch('dekezs', 'en', 'English');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(disk.files, hasLength(2));
    Wiktionary.reset();
    Wiktionary.store = cache();
    final net = <String>[];
    expect(await offline(net).lookup('dekeZ', 'en', 'English'), isNotNull);
    expect(net, isEmpty);
  });

  test('a storage that fails leaves lookups working', () async {
    Wiktionary.store = WordCache(_BrokenStorage(), now: () => clock);
    final (w, log) = fake();
    expect(await w.lookup('maison', 'en', 'French'), isNotNull);
    await settle();
    Wiktionary.reset();
    final requests = log.length;
    expect(await w.lookup('maison', 'en', 'French'), isNotNull);
    expect(log.length, greaterThan(requests));
  });

  test(
    'the folder storage keeps entries as files, and survives a restart',
    () async {
      final dir = Directory.systemTemp.createTempSync('wikt-cache');
      addTearDown(() => dir.deleteSync(recursive: true));
      WordCache onDisk() => WordCache(
        DirectoryWordCacheStorage(() async => Directory('${dir.path}/c')),
        now: () => clock,
      );
      Wiktionary.store = onDisk();
      final (w, _) = fake();
      await w.lookup('maison', 'en', 'French');
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final files = Directory('${dir.path}/c').listSync();
      expect(files, hasLength(1));
      expect(files.single.path, endsWith('.json'));
      Wiktionary.reset();
      Wiktionary.store = onDisk();
      final net = <String>[];
      expect(await offline(net).lookup('maison', 'en', 'French'), isNotNull);
      expect(net, isEmpty);
      clock = clock.add(const Duration(days: 7));
      await onDisk().prune();
      expect(Directory('${dir.path}/c').listSync(), isEmpty);
    },
  );
}
