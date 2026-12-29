import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/backup.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/l10n/tr.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/reignite.dart';
import 'package:lexodle/streak_week.dart';
import 'package:lexodle/today_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const today = '2026-11-13';

  setUp(() async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
    // friday 2026-11-13, in India
    dailyClock = () => DateTime.utc(2026, 11, 13, 6);
    appState.setup(lang: 'en', length: 5, tries: 6, mode: GameMode.classic);
    appState.dailyLogOf('en').clear();
    for (final d in ['2026-11-09', '2026-11-10']) {
      appState.recordDaily(d, dailySolved, lang: 'en');
    }
    appState.lex.balance = 150;
  });
  tearDown(() => dailyClock = DateTime.now);

  group('the offer', () {
    Map<String, int> log(List<String> days, [int tier = dailySolved]) => {
      for (final d in days) d: tier,
    };

    test('covers one to three missed days', () {
      final l = log(['2026-11-08', '2026-11-09']);
      expect(reigniteOfferOf(l, '2026-11-10'), isNull);
      expect(reigniteOfferOf(l, '2026-11-11')!.days, ['2026-11-10']);
      expect(reigniteOfferOf(l, today)!.days, hasLength(3));
      expect(reigniteOfferOf(l, today)!.streak, 2);
      expect(reigniteOfferOf(l, '2026-11-14'), isNull);
    });

    test('is not made for a lost daily, or once today is played', () {
      final l = log(['2026-11-09']);
      l['2026-11-11'] = dailyMissed;
      expect(reigniteOfferOf(l, today), isNull);
      expect(reigniteOfferOf(l, '2026-11-12'), isNull);
      expect(reigniteOfferOf(log(['2026-11-11', today]), today), isNull);
    });

    test('a skipped day neither adds nor breaks', () {
      final l = log(['2026-11-09', '2026-11-11']);
      l['2026-11-10'] = dailySkipped;
      expect(dailyStreakOf(l, '2026-11-11'), 2);
      expect(dailyStreakOf(l, '2026-11-12'), 2);
      expect(dailyStreakOf(l, today), 0);
    });
  });

  test('reigniting takes 100 lex, marks the days and keeps the count', () {
    expect(appState.dailyStreakFor('en'), 0);
    expect(appState.reignite('en', GameMode.classic), isTrue);
    expect(appState.lex.balance, 50);
    expect(appState.lex.ledger.last.why, 'reignite');
    expect(appState.dailyLogOf('en')['2026-11-11'], dailySkipped);
    expect(appState.dailyLogOf('en')['2026-11-12'], dailySkipped);
    expect(appState.dailyStreakFor('en'), 2);
    expect(appState.reignite('en', GameMode.classic), isFalse);
    expect(appState.recordDaily(today, dailySolved), 3);
  });

  test('not offered below 100 lex, or in another mode', () {
    appState.lex.balance = 99;
    expect(appState.reigniteOffer('en', GameMode.classic), isNull);
    appState.lex.balance = 100;
    expect(appState.reigniteOffer('en', GameMode.classic), isNotNull);
    expect(appState.reigniteOffer('en', GameMode.quartet), isNull);
    expect(appState.reigniteOffer('de', GameMode.classic), isNull);
  });

  test('turned down, it stays away until a streak fails again', () async {
    appState.declineReignite('en', GameMode.classic);
    expect(appState.reigniteOffer('en', GameMode.classic), isNull);
    await appState.load();
    appState.lex.balance = 150;
    expect(appState.reigniteOffer('en', GameMode.classic), isNull);
    dailyClock = () => DateTime.utc(2026, 11, 20, 6);
    appState.recordDaily('2026-11-18', dailySolved, lang: 'en');
    expect(appState.reigniteOffer('en', GameMode.classic)!.streak, 1);
  });

  test('a backup and a reload keep the skipped days', () async {
    appState.reignite('en', GameMode.classic);
    final text = backupToText(appState);
    await appState.load();
    expect(appState.dailyStreakFor('en'), 2);
    final b = parseBackup(text);
    expect(b.languages!['en']!.dailyLog!['2026-11-11'], dailySkipped);
  });

  Future<void> ask(WidgetTester tester, {double scale = 1, Size? size}) async {
    await tester.binding.setSurfaceSize(size ?? const Size(420, 900));
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  maybeShowReignite(context, GameMode.classic, today),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
  }

  testWidgets('the sheet reignites', (tester) async {
    await ask(tester);
    await tester.tap(find.byKey(const ValueKey('reignite-yes')));
    await tester.pumpAndSettle();
    expect(appState.dailyStreakFor('en'), 2);
    expect(appState.lex.balance, 50);
  });

  testWidgets('nothing is taken once the day has turned', (tester) async {
    await ask(tester);
    dailyClock = () => DateTime.utc(2026, 11, 14, 6);
    await tester.tap(find.byKey(const ValueKey('reignite-yes')));
    await tester.pumpAndSettle();
    expect(appState.lex.balance, 150);
    expect(appState.dailyLogOf('en')['2026-11-13'], isNull);
  });

  testWidgets('a second yes takes nothing more', (tester) async {
    expect(appState.reignite('en', GameMode.classic), isTrue);
    appState.lex.balance = 150;
    expect(appState.reignite('en', GameMode.classic), isFalse);
    expect(appState.lex.balance, 150);
  });

  testWidgets('a tap outside the sheet turns it down', (tester) async {
    await ask(tester);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reignite-sheet')), findsNothing);
    expect(appState.lex.balance, 150);
    expect(appState.reigniteOffer('en', GameMode.classic), isNull);
  });

  testWidgets('huge text on a small screen does not overflow', (tester) async {
    for (final (i, l) in ['de', 'hu'].indexed) {
      if (i == 1) {
        appState.recordDaily('2026-11-11', dailySolved, lang: 'en');
      }
      applyUiLang(l);
      await ask(tester, scale: 2, size: const Size(320, 568));
      expect(find.byKey(const ValueKey('reignite-sheet')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
    applyUiLang('en');
  });

  testWidgets('today says the streak waits', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1200));
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: TodayPage())),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('today-reignite-classic')),
      findsOneWidget,
    );
  });

  testWidgets('the week marks a skipped day', (tester) async {
    appState.reignite('en', GameMode.classic);
    await tester.binding.setSurfaceSize(const Size(420, 1200));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: StreakWeek())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sw-skip-w-2026-11-11')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
