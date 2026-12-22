// The tip line of a quartet and a relay race (#281), and the share of a
// finished game in the top bar (#300), on a 360 by 640 phone between Android's
// bars, in the app's own font.
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/gesture_tips.dart';
import 'package:lexodle/keyboard.dart';
import 'package:lexodle/lex_widgets.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/multi_game.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/swipe_clear.dart';
import 'package:lexodle/ui.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/system_bars.dart';

Future<ByteData> _bytes(String path) async =>
    ByteData.view((await File(path).readAsBytes()).buffer);

final _tip = find.byKey(const ValueKey('gesture-tip'));
final _share = find.byKey(const ValueKey('header-share'));
final _rules = find.byKey(const ValueKey('help-button'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await (FontLoader('JetBrainsMono')
          ..addFont(_bytes('assets/fonts/JetBrainsMono-Regular.ttf'))
          ..addFont(_bytes('assets/fonts/JetBrainsMono-Bold.ttf')))
        .load();
  });

  Future<void> open(WidgetTester tester, GameMode mode) async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(
      top: systemBarTop,
      bottom: systemBarBottom,
    );
    addTearDown(tester.view.reset);
    await appState.load();
    appState.lex.veteran = true;
    appState.lex.balance = 100;
    appState.setup(lang: 'en', length: 5, tries: 8, mode: mode);
    final bank = (await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    ))!;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: mode.multi
            ? MultiGamePage(bank: bank, random: Random(7))
            : GamePage(bank: bank, mode: mode, random: Random(7)),
        onGenerateRoute: onGenerateRoute,
      ),
    );
    await tester.pumpAndSettle();
  }

  List<String> answersOf(WidgetTester tester, GameMode mode) => mode.multi
      ? [
          for (final b in (tester.state(
            find.byType(MultiGamePage),
          ) as dynamic).game.boards)
            b.answer as String,
        ]
      : [(tester.state(find.byType(GamePage)) as dynamic).answer as String];

  Future<void> play(WidgetTester tester, String word) async {
    for (final ch in word.split('')) {
      await tester.sendKeyEvent(
        LogicalKeyboardKey(ch.codeUnitAt(0)),
        character: ch,
      );
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
  }

  for (final mode in [GameMode.quartet, GameMode.relay]) {
    group(mode.name, () {
      testWidgets('one tip under the tries left, and the game still fits', (
        tester,
      ) async {
        await open(tester, mode);
        expect(tester.takeException(), isNull);
        expect(_tip, findsOneWidget);
        expect(find.text(tipText(Gesture.lockTile)), findsOneWidget);
        expect(appState.gestureTips.counts[Gesture.lockTile]!.shown, 1);
        final tip = tester.getRect(_tip);
        final left = tester.getRect(find.textContaining('tries left'));
        expect(tip.top, greaterThanOrEqualTo(left.bottom));
        expect(
          tip.bottom,
          lessThanOrEqualTo(tester.getTopLeft(find.byType(HintBar)).dy),
        );
        // the keyboard is whole, over the gesture handle
        final keys = tester.getRect(find.byType(LetterKeyboard));
        expect(keys.bottom, lessThanOrEqualTo(640 - systemBarBottom));
        // the row being typed is clear of the tries left
        final row = tester.getRect(
          find.byWidgetPredicate((w) => w is MarkTile && w.cursor).first,
        );
        expect(row.bottom, lessThanOrEqualTo(left.top));
        // and the last row of the last board scrolls clear of them too
        // (dragged by the top of the boards: the float is over their middle)
        await tester.dragFrom(
          tester.getTopLeft(find.byKey(const ValueKey('boards-scroll'))) +
              const Offset(180, 20),
          const Offset(0, -2000),
        );
        await tester.pumpAndSettle();
        expect(
          tester.getRect(find.byType(MarkTile).last).bottom,
          lessThanOrEqualTo(left.top),
        );
      });

      testWidgets('"got it" puts it away', (tester) async {
        await open(tester, mode);
        await tester.tap(find.byKey(const ValueKey('gesture-tip-dismiss')));
        await tester.pump();
        expect(_tip, findsNothing);
        expect(appState.gestureTips.counts[Gesture.lockTile]!.lastDismissed, 0);
      });

      testWidgets('each gesture counts as used', (tester) async {
        await open(tester, mode);
        int used(Gesture g) => appState.gestureTips.counts[g]!.lastUsed;
        final cursor = find
            .byWidgetPredicate((w) => w is MarkTile && w.cursor)
            .first;
        await tester.tap(cursor);
        await tester.pump();
        // (the first tap on the cursor's tile may lock it already)
        if (used(Gesture.lockTile) < 0) {
          await tester.tap(cursor);
          await tester.pump();
        }
        expect(used(Gesture.lockTile), 0);
        expect(_tip, findsNothing);
        expect(used(Gesture.swipeClear), -1);
        tester
            .widgetList<SwipeClear>(find.byType(SwipeClear))
            .firstWhere((s) => s.onClear != null)
            .onClear!();
        expect(used(Gesture.swipeClear), 0);
        expect(used(Gesture.spaceDrag), -1);
        tester.widget<LetterKeyboard>(find.byType(LetterKeyboard)).onCursor!(1);
        expect(used(Gesture.spaceDrag), 0);
        await tester.pump();
        expect(used(Gesture.holdHint), -1);
        await tester.tap(find.byType(HintBar));
        await tester.pump();
        tester.widget<HintHoldRow>(find.byType(HintHoldRow).first).onBuy();
        expect(used(Gesture.holdHint), 0);
        await tester.pumpAndSettle(const Duration(seconds: 5));
      });
    });
  }

  for (final mode in [
    GameMode.classic,
    GameMode.blind,
    GameMode.lockdown,
    GameMode.quartet,
    GameMode.relay,
  ]) {
    testWidgets('${mode.name}: the top bar says rules in play, share once '
        'it is over', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, mode);
      expect(_rules, findsOneWidget);
      expect(_share, findsNothing);
      for (final w in answersOf(tester, mode)) {
        await play(tester, w);
      }
      expect(tester.takeException(), isNull);
      expect(_rules, findsNothing);
      expect(_share, findsOneWidget);
      // the same place and size as the rules, clear of the title
      final r = tester.getRect(_share);
      expect(r.height, 48);
      expect(r.width, greaterThanOrEqualTo(48));
      expect(r.right, 360);
      expect(
        tester.getRect(find.byKey(const ValueKey('game-title'))).right,
        lessThan(r.left),
      );
      expect(
        tester.getSemantics(
          find.descendant(of: _share, matching: find.text('share')),
        ),
        isSemantics(isButton: true, label: 'share', tooltip: 'share your game'),
      );
      // the end sheet keeps its own, and both open the same sheet
      expect(
        find.byKey(const ValueKey('share-result'), skipOffstage: false),
        findsOneWidget,
      );
      await tester.tap(_share);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('share-preview')), findsOneWidget);
      handle.dispose();
    });
  }

  testWidgets('a game with nothing to share keeps the rules', (tester) async {
    await open(tester, GameMode.equations);
    final answer = answersOf(tester, GameMode.equations).single;
    for (final ch in answer.split('')) {
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA, character: ch);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.textContaining('solved in 1'), findsOneWidget);
    expect(_share, findsNothing);
    expect(_rules, findsOneWidget);
  });
}
