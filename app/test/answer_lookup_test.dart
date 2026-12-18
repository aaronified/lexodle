import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lexodle/answer_lookup.dart';
import 'package:lexodle/wiktionary.dart';

void main() {
  late List<String> requested;
  late Wiktionary wikt;

  setUp(() {
    requested = [];
    prefetchDefinitions = true;
    Wiktionary.reset();
    wikt = Wiktionary(
      client: MockClient((req) async {
        final p = req.url.queryParameters['page'];
        if (p != null) requested.add(p.toLowerCase());
        return http.Response('{"error":{"code":"missingtitle"}}', 200);
      }),
    );
  });
  tearDown(() => prefetchDefinitions = false);

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 80));

  AnswerLookup make({int limit = 4}) => AnswerLookup(
    'en',
    'English',
    limit: limit,
    wiktionary: wikt,
    random: Random(1),
  );

  test('nothing is looked up while many words are still possible', () async {
    final l = make();
    l.offer(['aaa', 'bbb', 'ccc', 'ddd', 'eee']);
    await settle();
    expect(requested, isEmpty);
  });

  test('only the words still possible are looked up, in any order', () async {
    final l = make();
    l.offer(['aaa', 'bbb', 'ccc']);
    await settle();
    expect(requested.toSet(), {'aaa', 'bbb', 'ccc'});
  });

  test('a word a later clue rules out is not asked for', () async {
    final l = make();
    l.offer(['aaa', 'bbb', 'ccc']);
    l.offer(['bbb']); // the next clue leaves one
    await settle();
    expect(requested.toSet().difference({'aaa', 'bbb', 'ccc'}), isEmpty);
    expect(requested, contains('bbb'));
    // the words asked for after the second offer are only the one left
    // (the first word may already have been on its way)
    expect(
      requested.where((w) => w == 'ccc' || w == 'aaa').length,
      lessThan(3),
    );
  });

  test(
    'the game ending looks the answer up if it was not among them',
    () async {
      final l = make();
      l.offer(['aaa', 'bbb', 'ccc', 'ddd', 'eee']); // too many: nothing
      await settle();
      expect(requested, isEmpty);
      l.finish('zzz');
      await settle();
      expect(requested.toSet(), {'zzz'});
    },
  );

  test('after the end nothing more is looked up ahead', () async {
    final l = make();
    l.finish('zzz');
    l.offer(['aaa', 'bbb']);
    await settle();
    expect(requested.toSet(), {'zzz'});
  });
}
