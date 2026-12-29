import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lexodle/word_info.dart';
import 'package:lexodle/wiktionary.dart';
import 'package:lexodle/words.dart';

const _english = Language('en', 'English', 'English', [5]);

/// The Wiktionary answer for a word with no entry.
final _noEntry = http.Response('{"error":{"code":"missingtitle"}}', 200);

/// The Wiktionary answer for a word with an entry: the about fixture's
/// English section, as the lookup asks for its sections and then its text.
http.Response _entry(Uri url) {
  if (url.queryParameters['prop'] == 'sections') {
    return http.Response(
      jsonEncode({
        'parse': {
          'sections': [
            {'line': 'English', 'toclevel': 1, 'index': '1'},
          ],
        },
      }),
      200,
    );
  }
  final html = File('test/fixtures/en-about.html').readAsStringSync();
  return http.Response.bytes(
    utf8.encode(
      jsonEncode({
        'parse': {'text': html},
      }),
    ),
    200,
  );
}

/// Fake Wiktionary: every request waits for [gate], then gets [answer].
void _fakeWiktionary(Future<void> gate, http.Response Function(Uri) answer) {
  Wiktionary.shared = Wiktionary(
    client: MockClient((req) async {
      await gate;
      return answer(req.url);
    }),
  );
}

/// The lookup runs as real async work (its fake answers are read outside the
/// fake clock), so wait for it there, then draw the result.
Future<void> _settle(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 200)),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> _pumpView(WidgetTester tester) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(
      // scrolls, as the end sheet does, so a whole entry fits the test screen
      body: SingleChildScrollView(
        child: WordInfoView(
          word: 'about',
          language: _english,
          showWord: true,
          trailing: const SizedBox(
            key: ValueKey('mark'),
            width: 48,
            height: 48,
          ),
        ),
      ),
    ),
  ),
);

void main() {
  setUp(Wiktionary.reset);
  tearDown(() {
    Wiktionary.reset();
    Wiktionary.shared = Wiktionary();
  });

  testWidgets('the bookmark stays at the right end while the entry loads', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final gate = Completer<void>();
    _fakeWiktionary(gate.future, _entry);
    await _pumpView(tester);
    await tester.pump();
    expect(find.text('looking up in wiktionary…'), findsOneWidget);
    final viewRight = tester.getTopRight(find.byType(WordInfoView)).dx;
    expect(
      tester.getTopRight(find.byKey(const ValueKey('mark'))).dx,
      closeTo(viewRight, 0.5),
    );
    final loadingX = tester.getTopLeft(find.byKey(const ValueKey('mark'))).dx;

    // the entry arrives: the bookmark is where it was
    gate.complete();
    await _settle(tester);
    expect(find.text('looking up in wiktionary…'), findsNothing);
    expect(find.byType(WordInfoBody), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('mark'))).dx,
      closeTo(loadingX, 0.5),
    );
  });

  testWidgets('the bookmark stays at the right end for a word with no entry', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final gate = Completer<void>();
    _fakeWiktionary(gate.future, (_) => _noEntry);
    await _pumpView(tester);
    await tester.pump();
    final viewRight = tester.getTopRight(find.byType(WordInfoView)).dx;

    gate.complete();
    await _settle(tester);
    expect(find.text('no wiktionary entry for this word'), findsOneWidget);
    expect(
      tester.getTopRight(find.byKey(const ValueKey('mark'))).dx,
      closeTo(viewRight, 0.5),
    );
  });

  testWidgets('the word leads its pronunciation row, the bookmark ends it', (
    tester,
  ) async {
    final noun = PosBlock('noun')..senses.add(Sense('a crowbar'));
    final info = WordInfo(
      url: 'https://en.wiktionary.org/wiki/jemmy',
      ipa: const ['-ɛmi'],
      audio: 'https://example.org/jemmy.ogg',
      blocks: [noun],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WordInfoBody(
            info: info,
            word: 'jemmy',
            saved: const Icon(Icons.bookmark, key: ValueKey('mark')),
          ),
        ),
      ),
    );
    final word = tester.getTopLeft(find.text('jemmy')).dx;
    final ipa = tester.getTopLeft(find.text('-ɛmi')).dx;
    final listen = tester
        .getTopLeft(find.byKey(const ValueKey('word-listen')))
        .dx;
    final mark = tester.getTopLeft(find.byKey(const ValueKey('mark'))).dx;
    expect(word, lessThan(ipa));
    expect(ipa, lessThan(listen));
    expect(listen, lessThan(mark));
    // the bookmark is right aligned
    expect(
      tester.getTopRight(find.byKey(const ValueKey('mark'))).dx,
      greaterThan(tester.getSize(find.byType(Scaffold)).width - 40),
    );
    // on one row
    expect(
      (tester.getCenter(find.text('jemmy')).dy -
              tester.getCenter(find.byKey(const ValueKey('mark'))).dy)
          .abs(),
      lessThan(8),
    );
  });

  Future<void> pumpEnd(WidgetTester tester, double scale) => tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(scale)),
        child: const Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                WordInfoView(
                  word: 'about',
                  language: _english,
                  showWord: true,
                  collapsible: true,
                  trailing: SizedBox(width: 48, height: 48),
                ),
                Text('under it'),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  testWidgets('the end panel entry: one meaning, then all, with no jump', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final gate = Completer<void>();
    _fakeWiktionary(gate.future, _entry);
    await pumpEnd(tester, 1);
    await tester.pump();
    final under = tester.getTopLeft(find.text('under it')).dy;

    gate.complete();
    await _settle(tester);
    expect(find.byKey(const ValueKey('word-first-meaning')), findsOneWidget);
    expect(find.byType(OutlinedButton), findsNothing);
    expect(tester.getTopLeft(find.text('under it')).dy, closeTo(under, 4));

    await tester.tap(find.text('more about this word'));
    await tester.pump();
    expect(find.byKey(const ValueKey('word-first-meaning')), findsNothing);
    expect(find.byType(OutlinedButton), findsOneWidget);
    await tester.ensureVisible(find.text('less'));
    await tester.pump();
    await tester.tap(find.text('less'));
    await tester.pump();
    expect(find.byKey(const ValueKey('word-first-meaning')), findsOneWidget);
  });

  testWidgets('the end panel entry fits huge text on a small screen', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    _fakeWiktionary(Future.value(), _entry);
    await pumpEnd(tester, 3);
    await tester.pump();
    expect(tester.takeException(), isNull);
    await _settle(tester);
    expect(tester.takeException(), isNull);
  });
}
