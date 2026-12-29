import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/celebration.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/flip_reveal.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/multi_game.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/sounds.dart';
import 'package:lexodle/store.dart' show achievements;
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final played = <String>[];
  setUp(() {
    played.clear();
    Sounds.onPlay = played.add;
  });
  tearDown(() {
    Sounds.onPlay = null;
    Flips.instant = true;
  });

  final panel = find.byKey(const ValueKey('over-panel'));
  final rain = find.byKey(const ValueKey('confetti-rain'));
  final burst = find.byKey(const ValueKey('confetti-burst'));
  final toast = find.byKey(const ValueKey('medal-toast'));

  Future<WordBank> open(WidgetTester tester, GameMode mode) async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    await appState.load();
    // every step of the ladder open, and no introduction over a daily
    appState.lex.veteran = true;
    appState.dailyIntroSeen = true;
    appState.setup(lang: 'en', length: 5, mode: mode);
    return (await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    ))!;
  }

  Widget app(Widget home, {bool still = false}) => MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: still),
      child: child!,
    ),
    home: home,
    onGenerateRoute: onGenerateRoute,
  );

  Future<void> classic(
    WidgetTester tester, {
    int tries = 6,
    bool practice = true,
    bool still = false,
  }) async {
    final bank = await open(tester, GameMode.classic);
    Flips.instant = false;
    await tester.pumpWidget(
      app(
        GamePage(
          bank: bank,
          mode: GameMode.classic,
          practice: practice,
          daily: Daily('2026-01-05', 'crane', length: 5, tries: tries),
        ),
        still: still,
      ),
    );
    await tester.pump();
  }

  Future<void> enter(WidgetTester tester, String w) async {
    for (final ch in w.split('')) {
      await tester.sendKeyEvent(
        LogicalKeyboardKey(ch.codeUnitAt(0)),
        character: ch,
      );
      await tester.pump();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
  }

  Future<void> wait(WidgetTester tester, int ms) async {
    await tester.pump(Duration(milliseconds: ms));
    await tester.pump();
  }

  testWidgets('a win: tiles click, the row hops, confetti falls and the end '
      'panel comes after the hop', (tester) async {
    await classic(tester);
    await enter(tester, 'crane');
    await wait(tester, 440);
    // a click for each of the five tiles, then the win
    expect(played, hasLength(6));
    expect(played.last, 'won');
    expect(panel, findsNothing);
    expect(rain, findsNothing);
    await wait(tester, 430);
    expect(rain, findsOneWidget);
    expect(panel, findsNothing);
    await wait(tester, 250);
    expect(panel, findsOneWidget);
    await tester.pumpAndSettle();
    expect(rain, findsNothing);
  });

  testWidgets('a tap during the hop brings the end panel at once', (
    tester,
  ) async {
    await classic(tester);
    await enter(tester, 'crane');
    await wait(tester, 440);
    expect(panel, findsNothing);
    await tester.tapAt(const Offset(10, 300));
    await tester.pump();
    expect(panel, findsOneWidget);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  });

  testWidgets('reduced motion: no hop or confetti, the panel at once and the '
      'sounds all the same', (tester) async {
    await classic(tester, still: true);
    await enter(tester, 'crane');
    expect(panel, findsOneWidget);
    expect(rain, findsNothing);
    // one click for the row, then the win
    expect(played, hasLength(2));
    expect(played.last, 'won');
    await tester.pumpAndSettle();
  });

  testWidgets('a loss has its sound and no confetti; a refused word its own', (
    tester,
  ) async {
    await classic(tester, tries: 1);
    await enter(tester, 'zzzzz');
    expect(played, ['reject']);
    for (var i = 0; i < 5; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    }
    await enter(tester, 'stare');
    await wait(tester, 440);
    expect(played.last, 'lost');
    expect(panel, findsOneWidget);
    await wait(tester, 500);
    expect(rain, findsNothing);
    await tester.pumpAndSettle();
  });

  testWidgets('what a win earns pops in a toast after the panel, and a game '
      'opened again plays none of it', (tester) async {
    await classic(tester, practice: false);
    await enter(tester, 'crane');
    await wait(tester, 440);
    await wait(tester, 700);
    expect(toast, findsNothing);
    await wait(tester, 620);
    expect(toast, findsOneWidget);
    expect(played.last, 'earned');
    await tester.pump();
    expect(burst, findsOneWidget);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    // the same day, opened again
    played.clear();
    final bank = (await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    ))!;
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      app(
        GamePage(
          bank: bank,
          mode: GameMode.classic,
          daily: const Daily('2026-01-05', 'crane', length: 5, tries: 6),
        ),
      ),
    );
    await tester.pump();
    expect(panel, findsOneWidget);
    await wait(tester, 700);
    await wait(tester, 700);
    expect(rain, findsNothing);
    expect(toast, findsNothing);
    expect(played, isEmpty);
    await tester.pumpAndSettle();
  });

  testWidgets('the medal toast over a screen with another behind it', (
    tester,
  ) async {
    await open(tester, GameMode.classic);
    Flips.instant = false;
    await tester.pumpWidget(
      MaterialApp(
        // the game's route over another: the messenger shows the toast in both
        initialRoute: '/game',
        routes: {
          '/': (_) => const Scaffold(),
          '/game': (_) => const Scaffold(body: Text('game')),
        },
      ),
    );
    await tester.pump();
    showMedalToast(tester.element(find.text('game')), [achievements.first]);
    await tester.pump();
    await tester.pump();
    expect(burst, findsOneWidget);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('a quartet board solved bursts and clicks, and the last one wins '
      'with confetti', (tester) async {
    final bank = await open(tester, GameMode.quartet);
    appState.setup(lang: 'en', length: 5, tries: 9, mode: GameMode.quartet);
    Flips.instant = false;
    await tester.pumpWidget(app(MultiGamePage(bank: bank, random: Random(7))));
    await tester.pump();
    final state = tester.state(find.byType(MultiGamePage)) as dynamic;
    final answers = [
      for (final b in state.game.boards as List)
        (b as dynamic).answer as String,
    ];
    await enter(tester, answers.first);
    await wait(tester, 440);
    expect(played.last, 'hint');
    expect(burst, findsOneWidget);
    await tester.pumpAndSettle();
    for (final w in answers.skip(1)) {
      played.clear();
      await enter(tester, w);
      await wait(tester, 440);
    }
    expect(played.last, 'won');
    expect(panel, findsNothing);
    await wait(tester, 430);
    expect(rain, findsOneWidget);
    await wait(tester, 250);
    expect(panel, findsOneWidget);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });
}
