import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/geography.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/multi_game.dart';
import 'package:lexodle/sender_marks.dart';
import 'package:lexodle/share_link.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'seenHowTo': true,
      'dailyIntroSeen': true,
    });
  });

  Future<WordBank> english(WidgetTester tester) async {
    await tester.runAsync(loadAppFonts);
    return (await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    ))!;
  }

  var games = 0;

  /// Pumps a game page of [answer] sent by [senders].
  Future<void> show(
    WidgetTester tester,
    WordBank bank,
    List<LinkSender> senders, {
    GameMode mode = GameMode.classic,
    List<String> answers = const ['crane'],
    int tries = 6,
    double scale = 1,
  }) async {
    final key = 'marks-${games++}';
    await tester.runAsync(appState.load);
    for (final s in senders) {
      appState.addLinkSender(key, s);
    }
    await tester.binding.setSurfaceSize(const Size(360, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final length = answers.first.length;
    await tester.pumpWidget(
      MaterialApp(
        key: ValueKey(key),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: mode.multi
            ? MultiGamePage(
                bank: bank,
                linkKey: key,
                daily: DailyMulti(
                  '',
                  mode,
                  answers,
                  length: length,
                  tries: tries,
                ),
              )
            : GamePage(
                bank: bank,
                mode: mode,
                linkKey: key,
                daily: Daily('', answers.first, length: length, tries: tries),
              ),
      ),
    );
    await tester.pumpAndSettle();
  }

  LinkSender sender(String id, String name, List<String> guesses) =>
      LinkSender(id: id, name: name, guesses: guesses);

  Finder mark(String id) => find.byKey(ValueKey('mark-$id'));
  Rect tile(WidgetTester tester, int r, int i) =>
      tester.getRect(find.byKey(ValueKey('tile-$r-$i')));

  testWidgets('no senders: no marks, and the tiles keep their size', (
    tester,
  ) async {
    final bank = await english(tester);
    await show(tester, bank, const []);
    expect(find.byType(SenderMarkGroup), findsNothing);
    expect(find.byType(MarkedRow), findsNothing);
    expect(tile(tester, 0, 0).width, 56);
  });

  testWidgets('a mark right of the row, and its toast', (tester) async {
    final bank = await english(tester);
    await show(tester, bank, [
      sender('aaaa', 'maya', ['slate', 'pound', 'moist', 'crane']),
    ]);
    final m = tester.getRect(mark('aaaa'));
    // the whole height of the row answers a tap
    expect(m.width, 20);
    expect(m.height, tile(tester, 3, 4).height);
    expect(m.left, greaterThan(tile(tester, 3, 4).right));
    expect(m.center.dy, closeTo(tile(tester, 3, 4).center.dy, .5));
    expect(m.right, lessThanOrEqualTo(360));
    expect(
      find.bySemanticsLabel('maya finished on try 4'),
      findsAtLeastNWidgets(1),
    );
    await tester.tap(mark('aaaa'));
    await tester.pumpAndSettle();
    expect(find.text('maya finished on try 4'), findsOneWidget);
  });

  testWidgets('two overlap, three become a count chip', (tester) async {
    final bank = await english(tester);
    await show(tester, bank, [
      sender('aaaa', 'maya', ['slate', 'crane']),
      sender('bbbb', 'jo', ['pound', 'crane']),
    ]);
    final a = tester.getRect(mark('aaaa')), b = tester.getRect(mark('bbbb'));
    expect(b.left - a.left, 17);
    expect(b.right, lessThanOrEqualTo(360));
    expect(a.left, greaterThan(tile(tester, 1, 4).right));

    await show(tester, bank, [
      sender('aaaa', 'maya', ['slate', 'crane']),
      sender('bbbb', 'jo', ['pound', 'crane']),
      sender('cccc', 'al', ['moist', 'crane']),
    ]);
    expect(mark('aaaa'), findsNothing);
    final chip = find.byKey(const ValueKey('mark-chip-1'));
    expect(find.descendant(of: chip, matching: find.text('3')), findsOneWidget);
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(find.text('maya, jo and al finished on try 2'), findsOneWidget);
  });

  testWidgets('an unsolved game has a red ring on its last try; invalid '
      'guesses have no mark', (tester) async {
    final bank = await english(tester);
    await show(tester, bank, [
      sender('aaaa', 'maya', List.filled(6, 'slate')),
      sender('bbbb', 'jo', const []),
      sender('cccc', 'al', ['zzzzz']),
      sender('dddd', 'bo', ['cranes']),
      sender('eeee', 'cy', List.filled(7, 'slate')),
      sender('ffff', 'di', ['crane', 'slate']),
    ]);
    expect(mark('aaaa'), findsOneWidget);
    for (final id in ['bbbb', 'cccc', 'dddd', 'eeee', 'ffff']) {
      expect(mark(id), findsNothing);
    }
    final box = tester.widget<Container>(
      find.descendant(of: mark('aaaa'), matching: find.byType(Container)),
    );
    final edge = (box.decoration! as BoxDecoration).border! as Border;
    final c = Theme.of(tester.element(mark('aaaa'))).colorScheme;
    expect(edge.top.color, c.error);
    await tester.ensureVisible(mark('aaaa'));
    await tester.pumpAndSettle();
    await tester.tap(mark('aaaa'));
    await tester.pumpAndSettle();
    expect(find.text('maya did not solve it in 6 tries'), findsOneWidget);
  });

  testWidgets('blind: a column right of the counts, tiles a little smaller', (
    tester,
  ) async {
    final bank = await english(tester);
    await show(tester, bank, const [], mode: GameMode.blind, tries: 9);
    final plain = tile(tester, 0, 0).width;
    await show(
      tester,
      bank,
      [
        sender('aaaa', 'maya', ['slate', 'crane']),
        sender('bbbb', 'jo', ['slate', 'pound', 'crane']),
        sender('cccc', 'al', ['moist', 'crane']),
      ],
      mode: GameMode.blind,
      tries: 9,
    );
    expect(plain - tile(tester, 0, 0).width, inInclusiveRange(1, 4));
    final counts = tester.getRect(find.byKey(const ValueKey('count-2-y')));
    final m = tester.getRect(mark('bbbb'));
    expect(m.left, greaterThan(counts.right));
    expect(m.right, lessThanOrEqualTo(360));
    final chip = find.byKey(const ValueKey('mark-chip-1'));
    expect(tester.getRect(chip).left, m.left);
    expect(tester.takeException(), isNull);
  });

  testWidgets('quartet: one mark in the gap of each pair', (tester) async {
    final bank = await english(tester);
    const words = ['crane', 'slate', 'pound', 'moist'];
    await show(
      tester,
      bank,
      [sender('aaaa', 'maya', words)],
      mode: GameMode.quartet,
      answers: words,
      tries: 9,
    );
    expect(mark('aaaa'), findsNWidgets(2));
    final left = tester.getRect(find.byKey(const ValueKey('board-caption-0')));
    final right = tester.getRect(find.byKey(const ValueKey('board-caption-1')));
    for (final e in mark('aaaa').evaluate()) {
      final r = tester.getRect(find.byElementPredicate((x) => x == e));
      // the whole gap answers a tap
      expect(r.width, greaterThanOrEqualTo(24));
      expect(r.left, greaterThan(left.left));
      expect(r.right, lessThanOrEqualTo(right.left));
    }
    expect(tester.takeException(), isNull);
    await tester.tap(mark('aaaa').first);
    await tester.pumpAndSettle();
    expect(find.text('maya finished on try 4'), findsOneWidget);
  });

  testWidgets('360 wide, 8 letters, two on a row: nothing overflows', (
    tester,
  ) async {
    final bank = await english(tester);
    final words = bank.answers(8);
    final senders = [
      sender('aaaa', 'maya', [words[1], words[0]]),
      sender('bbbb', 'alexandra-maria', [words[2], words[0]]),
    ];
    for (final scale in [1.0, 1.35]) {
      for (final mode in [GameMode.classic, GameMode.blind]) {
        await show(
          tester,
          bank,
          senders,
          mode: mode,
          answers: [words[0]],
          tries: 9,
          scale: scale,
        );
        expect(tester.takeException(), isNull, reason: '$mode $scale');
        final last = mode == GameMode.blind
            ? find.byKey(const ValueKey('mark-chip-1'))
            : mark('bbbb');
        expect(tester.getRect(last).right, lessThanOrEqualTo(360));
      }
      await show(
        tester,
        bank,
        senders,
        mode: GameMode.quartet,
        answers: words.sublist(0, 4),
        tries: 9,
        scale: scale,
      );
      expect(tester.takeException(), isNull, reason: 'quartet $scale');
    }
  });

  testWidgets('geography: left of the row, the second further out', (
    tester,
  ) async {
    final en = await english(tester);
    final bank = (await tester.runAsync(() => Geography.load(en.language)))!;
    final w = bank.answers(6);
    await show(
      tester,
      bank,
      [
        sender('aaaa', 'maya', [w[1], w[0]]),
        sender('bbbb', 'jo', [w[2], w[0]]),
      ],
      mode: GameMode.themed,
      answers: [w[0]],
    );
    final a = tester.getRect(mark('aaaa')), b = tester.getRect(mark('bbbb'));
    expect(a.right, lessThan(tile(tester, 1, 0).left));
    expect(a.left - b.left, 17);
    expect(b.left, greaterThanOrEqualTo(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('mastermind: a mark shows once its try is reached', (
    tester,
  ) async {
    final bank = await english(tester);
    await show(
      tester,
      bank,
      [
        sender('aaaa', 'maya', ['slate', 'crane']),
      ],
      mode: GameMode.mastermind,
      answers: ['     '],
      tries: 0,
    );
    expect(mark('aaaa'), findsNothing);
    for (final ch in 'pound'.split('')) {
      await tester.sendKeyEvent(
        LogicalKeyboardKey(ch.codeUnitAt(0)),
        character: ch,
      );
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(mark('aaaa'), findsOneWidget);
  });

  test('a lockdown that stopped early says the try it stopped after', () {
    final s = LinkSender(name: 'maya', id: 'k3x7', guesses: const ['slate']);
    expect(
      markText([SenderMark(s, 'maya', 2, solved: false)], 6),
      'maya did not solve it, stopped after try 3',
    );
    expect(
      markText([SenderMark(s, 'maya', 5, solved: false)], 6),
      'maya did not solve it in 6 tries',
    );
  });
}
