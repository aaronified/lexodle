import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lexodle/clock.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/my_dailies.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/today_prefs.dart';
import 'package:lexodle/today_page.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// "next daily" on the end sheet of a daily (#308).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late String today;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'seenHowTo': true,
      'dailyIntroSeen': true,
    });
    dailyClock = DateTime.now;
    await appState.load();
    appState.setup(lang: 'en', mode: GameMode.classic);
    today = dailyDate();
    appState.myDailies = MyDailies();
    appState.todaySort = TodaySort.status;
    appState.dailyOrder = [];
    appState.daily.clear();
    for (final m in GameMode.standard) {
      appState.dailyLogOf('en', m).clear();
    }
  });
  tearDown(() => dailyClock = DateTime.now);

  void choose(List<GameMode> modes) {
    for (final m in modes) {
      appState.chooseDaily('en', m, on: true);
    }
  }

  group('the next daily', () {
    test('is the first not done, in the order today lists them', () {
      choose([GameMode.quartet, GameMode.relay, GameMode.lockdown]);
      appState.recordDaily(today, dailySolved);
      appState.recordDaily(today, dailyMissed, mode: GameMode.relay);
      appState.saveDaily('en', today, ['crane'], mode: GameMode.lockdown);
      // by status: in progress (lockdown) before not started (quartet)
      expect(nextDailyOf('en', today), GameMode.lockdown);
      // the game just played is never its own next
      expect(
        nextDailyOf('en', today, except: GameMode.lockdown),
        GameMode.quartet,
      );
    });

    test('is none once every other daily is done', () {
      choose([GameMode.quartet]);
      appState.recordDaily(today, dailySolved);
      appState.recordDaily(today, dailyMissed, mode: GameMode.quartet);
      expect(nextDailyOf('en', today, except: GameMode.classic), isNull);
    });

    test('is none for a player with classic only', () {
      expect(appState.dailiesOf('en'), [GameMode.classic]);
      expect(nextDailyOf('en', today, except: GameMode.classic), isNull);
    });
  });

  group('the end sheet of a daily', () {
    Future<WordBank> bankOf(WidgetTester tester) async =>
        (await tester.runAsync(
          () async => WordBank.load(
            (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
          ),
        ))!;

    /// Plays today's classic daily to its end, in one guess; [opened]
    /// collects the daily routes pushed from the end sheet.
    Future<void> solve(WidgetTester tester, List<Object?> opened) async {
      await tester.binding.setSurfaceSize(const Size(420, 1700));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final bank = await bankOf(tester);
      final daily = Daily.of(bank)!;
      await tester.pumpWidget(
        MaterialApp(
          home: GamePage(bank: bank, daily: daily),
          onGenerateRoute: (s) {
            if (s.name == Routes.daily) {
              opened.add(s.arguments);
              return MaterialPageRoute<void>(
                settings: s,
                builder: (_) => const Text('opened'),
              );
            }
            return onGenerateRoute(s);
          },
        ),
      );
      await tester.pump();
      for (final ch in daily.answer.split('')) {
        await tester.sendKeyEvent(
          LogicalKeyboardKey(ch.codeUnitAt(0)),
          character: ch,
        );
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('solved in 1 of 6'), findsOneWidget);
    }

    testWidgets('opens the next daily not done, in place of replay', (
      tester,
    ) async {
      // the clock's server does not answer: the daily opens all the same
      final factory = TrustedClock.clientFactory;
      TrustedClock.clientFactory = () =>
          MockClient((_) async => http.Response('', 500));
      addTearDown(() => TrustedClock.clientFactory = factory);
      choose([GameMode.quartet]);
      final opened = <Object?>[];
      await solve(tester, opened);
      expect(find.text('replay'), findsNothing);
      expect(find.byKey(const ValueKey('next-daily')), findsOneWidget);
      await tester.tap(find.text('next daily'));
      // the clock is asked first: its answer (none) takes a few frames
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.pumpAndSettle();
      expect(opened, [GameMode.quartet]);
      expect(find.text('opened'), findsOneWidget);
      // in place of the game: back goes where the game came from
      expect(find.byType(GamePage), findsNothing);
    });

    testWidgets('is not there when no other daily is left', (tester) async {
      final opened = <Object?>[];
      await solve(tester, opened);
      expect(find.text('next daily'), findsNothing);
      expect(find.text('replay'), findsNothing);
    });
  });
}
