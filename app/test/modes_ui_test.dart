import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/keyboard.dart';
import 'package:lexodle/game_modes_dialog.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/multi_game.dart';
import 'package:lexodle/stepper_choice.dart';
import 'package:lexodle/store.dart';
import 'package:lexodle/ui.dart' show MarkTile;
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({'seenHowTo': true}));

  testWidgets('game modes: mode, shared letters, helper, play and the solver', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    await appState.load();
    appState.setup(lang: 'fr', length: 4, mode: GameMode.classic, share: 10);
    await tester.pumpWidget(const LexodleApp());
    await tester.pumpAndSettle();

    // the home screen keeps only the game itself: no helper, no solver
    expect(find.text('helper'), findsNothing);
    expect(find.text('solver'), findsNothing);
    expect(find.text('play'), findsOneWidget);

    await tester.tap(find.byTooltip('game modes'));
    await tester.pumpAndSettle();
    expect(find.text('game modes'), findsWidgets);
    expect(find.byType(GameModesDialog), findsOneWidget);
    expect(find.byKey(const ValueKey('mode-stepper')), findsOneWidget);
    expect(find.text('helper'), findsOneWidget);
    // the solver and learn are in the learn tab now (#379)
    expect(find.text('open the solver'), findsNothing);
    expect(find.byKey(const ValueKey('settings-play')), findsOneWidget);
    // diy is in you > play, not here
    expect(find.byKey(const ValueKey('settings-diy')), findsNothing);
    // one word has nothing to share: there is no shared-letters setting
    expect(find.text('shared letters'), findsNothing);
    expect(find.byKey(const ValueKey('share-slider')), findsNothing);

    // quartet brings the shared-letters dot slider, 0 to 30 in steps of 5
    appState.setup(mode: GameMode.quartet);
    await tester.pumpAndSettle();
    expect(find.text('shared letters'), findsOneWidget);
    expect(find.text('10%'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('slider-shared letters-dot-3')));
    await tester.pumpAndSettle();
    expect(appState.share, 15);
    expect(find.text('15%'), findsOneWidget);
    appState.setup(share: 0);
    await tester.pumpAndSettle();
    expect(find.text('0%'), findsOneWidget);

    // closing leaves the choice on the play button
    await tester.tap(find.byKey(const ValueKey('sheet-close')));
    await tester.pumpAndSettle();
    expect(find.byType(GameModesDialog), findsNothing);
    // (play says only play: the mode button above it names the mode)
    expect(find.widgetWithText(FilledButton, 'play'), findsOneWidget);
    expect(
      find.descendant(
        of: find.widgetWithText(FilledButton, 'play'),
        matching: find.text(GameMode.quartet.label),
      ),
      findsNothing,
    );
    expect(
      find.byKey(ValueKey('mode-name-${GameMode.quartet.name}')),
      findsOneWidget,
    );
  });

  testWidgets('the helper is greyed and fixed outside classic', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    await appState.load();
    appState.setup(
      lang: 'fr',
      length: 4,
      mode: GameMode.classic,
      helper: Helper.off,
    );
    await tester.pumpWidget(const LexodleApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('game modes'));
    await tester.pumpAndSettle();

    final fade = find.byKey(const ValueKey('helper-fade'));
    final next = find.descendant(
      of: fade,
      matching: find.byIcon(Icons.chevron_right),
    );
    bool off() => tester
        .widget<StepperChoice<Helper>>(
          find.byKey(const ValueKey('helper-stepper')),
        )
        .off;

    // classic: the helper is live and a chevron changes it
    expect(off(), isFalse);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(appState.helper, Helper.skill);

    // quartet and relay race: dimmed, and nothing changes it
    for (final m in [GameMode.quartet, GameMode.relay]) {
      appState.setup(mode: m);
      await tester.pumpAndSettle();
      expect(off(), isTrue, reason: '$m');
      await tester.tap(next, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(appState.helper, Helper.skill, reason: '$m: a tap does nothing');
      // nor does the keyboard: it cannot even focus the stepper
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(appState.helper, Helper.skill, reason: '$m: nor a key');
      // (the key may have moved the mode stepper on, which has the focus)
      appState.setup(mode: m);
      await tester.pumpAndSettle();
      // a screen reader says where the helper shows
      expect(
        tester
            .widget<StepperChoice<Helper>>(
              find.byKey(const ValueKey('helper-stepper')),
            )
            .semanticLabel,
        'helper, classic and lockdown only',
      );
    }

    // back to classic and it is live again
    appState.setup(mode: GameMode.classic);
    await tester.pumpAndSettle();
    expect(off(), isFalse);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(appState.helper, Helper.skillLuck);
  });

  test('mode and shared letters are kept and bounded', () async {
    SharedPreferences.setMockInitialValues({});
    await appState.load();
    appState.setup(mode: GameMode.relay, share: 99);
    expect(appState.share, 30, reason: 'the slider tops out at 30%');
    appState.setup(share: -5);
    expect(appState.share, 0);
    appState.setup(share: 20);
    final p = await SharedPreferences.getInstance();
    expect(p.getInt('mode'), GameMode.relay.index);
    expect(p.getInt('share'), 20);
  });

  group('multi-board screen', () {
    late WordBank bank;

    Future<void> open(WidgetTester tester, GameMode mode, int seed) async {
      await tester.binding.setSurfaceSize(const Size(420, 1700));
      await appState.load();
      appState.setup(lang: 'fr', length: 4, tries: 6, mode: mode, share: 10);
      bank = (await tester.runAsync(
        () async => WordBank.load(
          (await WordBank.languages()).firstWhere((l) => l.code == 'fr'),
        ),
      ))!;
      await tester.pumpWidget(
        MaterialApp(
          home: MultiGamePage(bank: bank, random: Random(seed)),
        ),
      );
      await tester.pump();
    }

    List<String> answers(int seed) => chooseTargets(
      bank.answers(4),
      bank.drawWeights(4, appState.draw),
      4,
      10,
      Random(seed),
    );

    // a letter with no key on a desktop keyboard (é, ß, ñ...) is tapped on the
    // screen's own keyboard, as a player would
    Future<void> typeKey(WidgetTester tester, String ch) async {
      if (RegExp(r'^[a-z]$').hasMatch(ch)) {
        await tester.sendKeyEvent(_key(ch), character: ch);
        return;
      }
      await tester.tap(
        find
            .descendant(
              of: find.byType(LetterKeyboard),
              matching: find.text(ch),
            )
            .first,
      );
      await tester.pump();
    }

    Future<void> type(WidgetTester tester, String w) async {
      for (final ch in w.split('')) {
        await typeKey(tester, ch);
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
    }

    testWidgets('quartet: nine tries at normal, solve all four', (
      tester,
    ) async {
      await open(tester, GameMode.quartet, 3);
      expect(find.text('0 of 4 solved · 9 tries left'), findsOneWidget);
      final a = answers(3);
      expect(a.toSet().length, 4);

      await type(tester, a[0]);
      // the keyboard now carries what each board says about the letters used
      expect(find.byKey(ValueKey('quad-${a[0][0]}')), findsOneWidget);
      expect(find.text('1 of 4 solved · 8 tries left'), findsOneWidget);
      expect(find.textContaining('1 · solved in 1'), findsOneWidget);
      for (final w in a.skip(1)) {
        await type(tester, w);
      }
      await tester.pumpAndSettle();
      expect(find.text('solved all 4 in 4 of 9'), findsOneWidget);
      expect(find.text('replay'), findsOneWidget);
      // the end panel has the bar to drag it, as a single game's does
      expect(find.byKey(const ValueKey('panel-handle')), findsOneWidget);
      await tester.drag(
        find.byKey(const ValueKey('panel-handle')),
        const Offset(0, 60),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('over-panel')), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      // each word a word row, named by its board, green as it was solved
      for (var i = 0; i < a.length; i++) {
        expect(find.text('board ${i + 1} · ${a[i]}'), findsOneWidget);
      }
    });

    testWidgets('relay race: ten tries, boards open in order', (tester) async {
      await open(tester, GameMode.relay, 5);
      expect(find.text('word 1 of 4 · 10 tries left'), findsOneWidget);
      final a = answers(5);
      await type(tester, a[0]);
      // whole keys, no four-way split, in a relay race
      expect(find.byKey(ValueKey('quad-${a[0][0]}')), findsNothing);
      expect(find.text('word 2 of 4 · 9 tries left'), findsOneWidget);
      expect(find.textContaining('1 · solved in 1'), findsOneWidget);
    });

    testWidgets('the quartet and the relay draw the cursor as classic does', (
      tester,
    ) async {
      for (final mode in [GameMode.quartet, GameMode.relay]) {
        await open(tester, mode, 5);
        // the tile being typed into glows and has the ink edge, in the shared tile
        final glowing = tester
            .widgetList<Container>(
              find.descendant(
                of: find.byType(MarkTile),
                matching: find.byType(Container),
              ),
            )
            .where((c) {
              final d = c.decoration;
              return d is BoxDecoration && (d.boxShadow?.isNotEmpty ?? false);
            });
        expect(glowing, isNotEmpty, reason: '$mode');
      }
    });

    testWidgets('a relay race does not carry a lock to the next target', (
      tester,
    ) async {
      await open(tester, GameMode.relay, 5);
      final a = answers(5);
      for (final ch in a[0].split('')) {
        await typeKey(tester, ch);
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(find.byKey(const ValueKey('locked')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      // the first target is solved; the second starts with nothing locked
      expect(find.text('word 2 of 4 · 9 tries left'), findsOneWidget);
      expect(find.byKey(const ValueKey('locked')), findsNothing);
    });

    testWidgets('a wrong word is turned away without costing a try', (
      tester,
    ) async {
      await open(tester, GameMode.quartet, 3);
      await type(tester, 'eeee');
      expect(find.text('not in the word list'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      expect(find.text('0 of 4 solved · 9 tries left'), findsOneWidget);
    });
  });
}

LogicalKeyboardKey _key(String ch) => LogicalKeyboardKey(ch.codeUnitAt(0));
