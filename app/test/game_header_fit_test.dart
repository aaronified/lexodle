import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/main.dart' show appState, buildTheme;
import 'package:lexodle/modes.dart';
import 'package:lexodle/multi_game.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fonts.dart';

void main() {
  late WordBank bank;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadAppFonts();
    bank = await WordBank.load(
      (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
    );
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
    appState.lex.veteran = true;
  });

  Future<void> open(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.35)),
          child: child!,
        ),
        home: page,
      ),
    );
    await tester.pump(const Duration(seconds: 1));
  }

  /// The title is whole: not cut off, no word broken, inside the bar.
  void expectWhole(WidgetTester tester, String text) {
    final title = find.byKey(const ValueKey('game-title'));
    expect(tester.widget<Text>(title).data, text);
    final p = tester.renderObject<RenderParagraph>(
      find.descendant(of: title, matching: find.byType(RichText)),
    );
    expect(p.didExceedMaxLines, isFalse, reason: 'cut off');
    for (final word in RegExp(r'\S+').allMatches(text)) {
      final boxes = p.getBoxesForSelection(
        TextSelection(baseOffset: word.start, extentOffset: word.end),
      );
      expect({for (final b in boxes) b.top}, hasLength(1), reason: word[0]);
    }
    expect(tester.getRect(title).bottom, lessThanOrEqualTo(56));
  }

  testWidgets('a classic title fits, with the rules button', (tester) async {
    await open(tester, GamePage(bank: bank));
    expectWhole(tester, '5 letters · 6 tries');
  });

  testWidgets('a classic title fits beside the share of a finished game', (
    tester,
  ) async {
    await open(tester, GamePage(bank: bank));
    for (final word in ['slate', 'crony', 'build', 'fight', 'mouse', 'dwarf']) {
      for (final ch in word.split('')) {
        await tester.sendKeyEvent(
          LogicalKeyboardKey(ch.codeUnitAt(0)),
          character: ch,
        );
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(seconds: 3));
    }
    // the scores are worked out off the test's clock
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.byKey(const ValueKey('header-share')), findsOneWidget);
    expectWhole(tester, '5 letters · 6 tries');
  });

  testWidgets('an equations title counts tiles, and fits', (tester) async {
    await open(tester, GamePage(bank: bank, mode: GameMode.equations));
    expectWhole(tester, '8 tiles · 5 tries');
  });

  testWidgets('a quartet title fits', (tester) async {
    appState.setup(mode: GameMode.quartet);
    await open(tester, MultiGamePage(bank: bank));
    expectWhole(tester, '5 letters · 9 tries');
  });
}
