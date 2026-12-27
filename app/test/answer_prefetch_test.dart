import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lexodle/answer_lookup.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/multi_game.dart';
import 'package:lexodle/wiktionary.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Every answer of a quartet or relay race has its entry asked for as soon as
/// the player can see it, and never before.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<String> requested;

  const missing = '{"error":{"code":"missingtitle"}}';

  MockClient fake([http.Response Function(String page)? reply]) =>
      MockClient((req) async {
        final page = req.url.queryParameters['page']!.toLowerCase();
        requested.add(page);
        return reply?.call(page) ?? http.Response(missing, 200);
      });

  setUp(() {
    requested = [];
    Wiktionary.reset();
    prefetchDefinitions = true;
  });
  tearDown(() => prefetchDefinitions = false);

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 80));

  group('the queue', () {
    test('an answer goes before the speculative words waiting', () async {
      final w = Wiktionary(client: fake());
      AnswerLookup(
        'en',
        'English',
        wiktionary: w,
        random: Random(1),
      ).offer(['aaa', 'bbb']);
      for (final x in ['ccc', 'ddd']) {
        w.lookup(x, 'en', 'English', ahead: true).ignore();
      }
      w.prefetch('zzz', 'en', 'English');
      await settle();
      expect(requested.first, 'zzz');
    });

    test('a word already waiting is moved forward when it is wanted', () async {
      final w = Wiktionary(client: fake());
      for (final x in ['aaa', 'bbb', 'ccc']) {
        w.lookup(x, 'en', 'English', ahead: true).ignore();
      }
      w.prefetch('ccc', 'en', 'English');
      await settle();
      expect(requested.where((r) => r != 'Ccc').first, 'ccc');
    });

    for (final (name, status, body) in [
      ('a 429', 429, 'slow down'),
      ('a rate limit error', 200, '{"error":{"code":"ratelimited"}}'),
    ]) {
      test('$name is a failure, not "no entry", and is asked again', () async {
        final w = Wiktionary(
          client: fake(
            (_) => http.Response(body, status, headers: {'retry-after': '0'}),
          ),
        );
        await expectLater(w.lookup('aaa', 'en', 'English'), throwsA(anything));
        final before = requested.length;
        await expectLater(w.lookup('aaa', 'en', 'English'), throwsA(anything));
        expect(requested.length, greaterThan(before));
      });
    }
  });

  group('the four boards', () {
    late WordBank bank;

    Future<void> load(WidgetTester tester, GameMode mode) async {
      SharedPreferences.setMockInitialValues({'seenHowTo': true});
      Wiktionary.shared = Wiktionary(client: fake());
      Wiktionary.reset();
      await tester.binding.setSurfaceSize(const Size(420, 1700));
      await appState.load();
      appState.setup(lang: 'en', length: 5, mode: mode, share: 10);
      bank = (await tester.runAsync(
        () async => WordBank.load(
          (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
        ),
      ))!;
    }

    Future<void> wait(WidgetTester tester) async {
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> type(WidgetTester tester, String w) async {
      for (final ch in w.split('')) {
        await tester.sendKeyEvent(
          LogicalKeyboardKey(ch.codeUnitAt(0)),
          character: ch,
        );
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
    }

    for (final mode in [GameMode.quartet, GameMode.relay]) {
      testWidgets('${mode.name}: a solved answer is fetched at once, a hidden '
          'one never', (tester) async {
        await load(tester, mode);
        final answers = chooseTargets(
          bank.answers(5),
          bank.drawWeights(5, appState.draw),
          4,
          10,
          Random(3),
        ).toList();
        await tester.pumpWidget(
          MaterialApp(
            home: MultiGamePage(bank: bank, random: Random(3)),
          ),
        );
        await wait(tester);
        expect(requested, isEmpty);
        await type(tester, answers.first);
        await wait(tester);
        expect(requested, contains(answers.first));
        for (final a in answers.skip(1)) {
          expect(requested, isNot(contains(a)));
        }
      });

      testWidgets(
        '${mode.name}: a finished day opened again fetches all four',
        (tester) async {
          await load(tester, mode);
          final daily = DailyMulti.of(bank, mode, '2026-11-01')!;
          appState.saveDaily(
            'en',
            daily.date,
            daily.answers,
            won: true,
            mode: mode,
          );
          await tester.pumpWidget(
            MaterialApp(
              home: MultiGamePage(bank: bank, daily: daily),
            ),
          );
          await wait(tester);
          expect(requested, containsAll(daily.answers));
        },
      );
    }
  });
}
