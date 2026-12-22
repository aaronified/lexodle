import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/compare_section.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/puzzle.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/share_link.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'seenHowTo': true,
      'dailyIntroSeen': true,
    });
  });

  Future<WordBank> english(WidgetTester tester) async => (await tester.runAsync(
    () async => WordBank.load(
      (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
    ),
  ))!;

  GameRow row(GameMode mode, List<String> answers, {int tries = 6}) => GameRow(
    id: 0,
    at: 0,
    lang: 'en',
    mode: mode,
    length: 5,
    tries: tries,
    pool: 2000,
    answers: answers,
    won: true,
  );

  const mine = CompareNumbers(
    guesses: 3,
    solved: true,
    skill: 70,
    luck: 10,
    risk: 20,
  );

  Future<void> show(
    WidgetTester tester,
    WordBank bank,
    GameRow game,
    List<LinkSender> senders, {
    bool measures = true,
    Size size = const Size(360, 640),
    double scale = 1,
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(scale),
          ),
          child: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: CompareSection(
                bank: bank,
                game: game,
                senders: senders,
                mine: mine,
                measures: measures,
              ),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
  }

  String said(WidgetTester tester, String measure) => tester
      .widget<Semantics>(find.byKey(ValueKey('compare-$measure')))
      .properties
      .label!;

  testWidgets('hidden with no senders, or none with guesses', (tester) async {
    final bank = await english(tester);
    final game = row(GameMode.classic, ['crane']);
    await show(tester, bank, game, const []);
    expect(find.text('how you compare'), findsNothing);
    await show(tester, bank, game, [LinkSender(id: 'aaaa')]);
    expect(find.text('how you compare'), findsNothing);
  });

  testWidgets('a sender whose guesses cannot be replayed is left out', (
    tester,
  ) async {
    final bank = await english(tester);
    await show(tester, bank, row(GameMode.classic, ['crane']), [
      LinkSender(id: 'aaaa', guesses: const ['zzzzz']),
      LinkSender(id: 'bbbb', guesses: const ['cranes']),
    ]);
    expect(find.text('how you compare'), findsNothing);
  });

  testWidgets('pills pick senders; an unsolved one is one try more; 360 wide '
      'at 1.35 does not overflow', (tester) async {
    final bank = await english(tester);
    final senders = [
      LinkSender(
        name: 'maya',
        id: 'aaaa',
        guesses: const ['slate', 'crane'],
        hinted: const [1],
      ),
      LinkSender(
        name: 'alexandra-maria',
        id: 'bbbb',
        guesses: const ['slate', 'pound', 'moist', 'brick', 'fight', 'jumpy'],
      ),
    ];
    for (final scale in [1.0, 1.35]) {
      await show(
        tester,
        bank,
        row(GameMode.classic, ['crane']),
        senders,
        scale: scale,
      );
      expect(tester.takeException(), isNull);
    }
    expect(
      said(tester, 'tries'),
      'tries: you 3, maya 2 with a hint, alexandra-maria not solved. '
      'you are 2nd of 3',
    );
    expect(said(tester, 'skill'), contains('maya '));
    expect(said(tester, 'skill'), isNot(contains('still working')));
    expect(said(tester, 'risk'), contains('safest'));
    expect(find.byIcon(Icons.lightbulb), findsOneWidget);

    Future<void> tap(String key) async {
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }

    await tap('compare-pill-aaaa');
    expect(said(tester, 'tries'), isNot(contains('alexandra')));
    expect(said(tester, 'tries'), contains('of 2'));
    // every sender picked means everyone
    await tester.ensureVisible(find.byKey(const ValueKey('compare-pill-bbbb')));
    await tap('compare-pill-bbbb');
    expect(said(tester, 'tries'), contains('of 3'));
    await tester.ensureVisible(find.byKey(const ValueKey('compare-everyone')));
    await tap('compare-pill-aaaa');
    await tap('compare-everyone');
    expect(said(tester, 'tries'), contains('of 3'));
  });

  testWidgets('circles keep the order of the values and stay apart', (
    tester,
  ) async {
    final bank = await english(tester);
    final game = row(GameMode.classic, ['crane']);
    final senders = [
      for (final (i, n) in [2, 4, 4, 5].indexed)
        LinkSender(
          id: 'aaa$i',
          guesses: [
            ...['slate', 'pound', 'moist', 'brick'].take(n - 1),
            'crane',
          ],
        ),
    ];
    await show(tester, bank, game, senders);
    double x(int i) =>
        tester.getTopLeft(find.byKey(ValueKey('compare-dot-tries-aaa$i'))).dx;
    for (var i = 1; i < senders.length; i++) {
      expect(x(i) - x(i - 1), greaterThanOrEqualTo(13.9), reason: 'circle $i');
    }
  });

  testWidgets('skill and risk are worked out once they unlock', (tester) async {
    final bank = await english(tester);
    final game = row(GameMode.classic, ['crane']);
    final senders = [
      LinkSender(id: 'aaaa', guesses: const ['slate', 'crane']),
    ];
    await show(tester, bank, game, senders, measures: false);
    await show(tester, bank, game, senders);
    expect(said(tester, 'skill'), isNot(contains('still working')));
  });

  testWidgets('before the measures open, the tries alone', (tester) async {
    final bank = await english(tester);
    await show(tester, bank, row(GameMode.classic, ['crane']), [
      LinkSender(id: 'aaaa', guesses: const ['crane']),
    ], measures: false);
    expect(find.byKey(const ValueKey('compare-tries')), findsOneWidget);
    for (final m in ['skill', 'luck', 'risk']) {
      expect(find.byKey(ValueKey('compare-$m')), findsNothing);
    }
  });

  testWidgets('a quartet has no risk', (tester) async {
    final bank = await english(tester);
    const words = ['crane', 'slate', 'pound', 'moist'];
    await show(tester, bank, row(GameMode.quartet, words, tries: 9), [
      LinkSender(id: 'aaaa', guesses: words),
    ]);
    expect(find.byKey(const ValueKey('compare-luck')), findsOneWidget);
    expect(find.byKey(const ValueKey('compare-risk')), findsNothing);
    expect(said(tester, 'tries'), contains('someone 4'));
    expect(said(tester, 'skill'), isNot(contains('still working')));
  });

  testWidgets('the end sheet of a game sent by link compares', (tester) async {
    final bank = await english(tester);
    await appState.load();
    final answer = bank.answers(5)[120];
    final link = linkWithSender(
      Puzzle.hashed(
        'en',
        GameMode.classic,
        length: 5,
        tries: 6,
        answers: [answer],
      ).link,
      LinkSender(name: 'maya', id: 'k3x7', guesses: [answer]),
    );
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        initialRoute: link.substring(link.indexOf('#') + 1),
        onGenerateRoute: onGenerateRoute,
        onGenerateInitialRoutes: onGenerateInitialRoutes,
      ),
    );
    await tester.pump();
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 2)));
    await tester.pumpAndSettle();
    expect(find.byType(GamePage), findsOneWidget);
    expect(find.byType(CompareSection), findsNothing);
    for (final ch in answer.split('')) {
      await tester.sendKeyEvent(
        LogicalKeyboardKey(ch.codeUnitAt(0)),
        character: ch,
      );
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('how you compare'), findsOneWidget);
  });

  test('a link carries the tries made after a hint', () {
    final s = LinkSender(
      id: 'abcd',
      guesses: const ['slate', 'pound', 'crane'],
      hinted: const [1, 2],
    );
    expect(s.query, endsWith('&x=1.2'));
    final q = Uri.splitQueryString(s.query);
    expect(LinkSender.parse(q)!.hinted, [1, 2]);
    expect(LinkSender.fromJson(s.toJson())!.hinted, [1, 2]);
    // an old link, or a damaged value
    expect(LinkSender.parse({'id': 'abcd'})!.hinted, isEmpty);
    for (final bad in ['', 'a', '1..2', '-1', '1.x', '999']) {
      expect(LinkSender.parse({'id': 'abcd', 'x': bad})!.hinted, isEmpty);
    }
    expect(LinkSender.fromJson({'id': 'abcd', 'x': 'no'})!.hinted, isEmpty);
    expect(LinkSender(id: 'abcd').query, isNot(contains('x=')));
  });
}
