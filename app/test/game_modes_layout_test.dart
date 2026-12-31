import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/difficulty.dart';
import 'package:lexodle/game_modes_dialog.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/mode_settings_page.dart' show DailyInfoSheet;
import 'package:lexodle/modes.dart';
import 'package:lexodle/page_sheet.dart';
import 'package:lexodle/stepper_choice.dart';
import 'package:lexodle/ui_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({'seenHowTo': true}));

  Future<void> open(WidgetTester tester, GameMode mode) async {
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await appState.load();
    appState.setup(lang: 'fr', length: 4, mode: mode, share: 10);
    await tester.pumpWidget(const LexodleApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('game modes'));
    await tester.pumpAndSettle();
  }

  testWidgets('game modes is a sheet like settings, attached to the bottom, '
      'with the close cross and the daily info in its header', (tester) async {
    await open(tester, GameMode.quartet);
    expect(find.byType(Dialog), findsNothing);
    expect(
      find.descendant(
        of: find.byType(GameModesDialog),
        matching: find.byType(PageSheet),
      ),
      findsOneWidget,
    );
    final frame = tester.getRect(
      find.descendant(
        of: find.byType(GameModesDialog),
        matching: find.byType(PageSheet),
      ),
    );
    // flush with the bottom and both sides, no inset
    final screen = tester.getSize(find.byType(LexodleApp));
    expect(frame.bottom, screen.height);
    expect(frame.left, 0);
    expect(frame.right, screen.width);
    expect(find.byKey(const ValueKey('sheet-close')), findsOneWidget);
    expect(find.byKey(const ValueKey('modes-daily-info')), findsOneWidget);
    // the daily's line is behind the info button, not in the body
    expect(find.byKey(const ValueKey('daily-note')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('modes-daily-info')));
    await tester.pumpAndSettle();
    expect(find.byType(DailyInfoSheet), findsOneWidget);
  });

  testWidgets(
    'game modes: the mode box, shared letters, the matrix, draw and helper '
    'side by side, then play alone',
    (tester) async {
      await open(tester, GameMode.quartet);
      Rect at(Finder f) {
        expect(f, findsOneWidget);
        return tester.getRect(f);
      }

      final mode = at(find.byKey(const ValueKey('mode-stepper')));
      final slider = at(find.byKey(const ValueKey('share-slider')));
      final matrix = at(find.byType(DifficultyMatrix));
      final draw = at(find.byKey(const ValueKey('draw-stepper')));
      final helper = at(find.byKey(const ValueKey('helper-fade')));
      final play = at(find.byKey(const ValueKey('settings-play')));
      expect(mode.bottom, lessThanOrEqualTo(slider.top));
      expect(slider.bottom, lessThanOrEqualTo(matrix.top));
      expect(matrix.bottom, lessThanOrEqualTo(draw.top));
      // the draw and the helper share a row, half the width each
      expect(draw.top, helper.top);
      expect(draw.right, lessThan(helper.left));
      expect((draw.width - helper.width).abs(), lessThan(1));
      expect(draw.bottom, lessThanOrEqualTo(play.top));
      // play has the last row to itself, full width: diy is in you > play;
      // learn and the solver are in learn
      expect(find.byKey(const ValueKey('settings-diy')), findsNothing);
      expect(play.left, closeTo(draw.left, 0.5));
      expect(play.right, closeTo(helper.right, 0.5));
      expect(find.byKey(const ValueKey('settings-learn')), findsNothing);
      expect(find.text('open the solver'), findsNothing);
      expect(find.text('solver'), findsNothing);
      // the mode box is full width, 56 high, with no caption beside it
      expect(mode.height, 56);
      expect(mode.width, closeTo(slider.width + 4, 0.5));
      expect(find.text('mode'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('mode-stepper')),
          matching: find.text('four at once · +3 tries'),
        ),
        findsOneWidget,
      );
      // the dim notes under the controls are gone
      for (final k in ['share-note', 'draw-note', 'largest-note']) {
        expect(find.byKey(ValueKey(k)), findsNothing, reason: k);
      }
    },
  );

  testWidgets("game modes: the modes' one-line descriptions", (tester) async {
    await open(tester, GameMode.classic);
    final stepper = tester.widget<StepperChoice<GameMode>>(
      find.byKey(const ValueKey('mode-stepper')),
    );
    expect(
      {for (final i in stepper.items) i.$1: i.$3},
      {
        GameMode.classic: 'one word',
        GameMode.duo: 'two at once · +1 try',
        GameMode.quartet: 'four at once · +3 tries',
        GameMode.relay: 'four in turn · +4 tries',
        GameMode.lockdown: 'right places lock · lose hearts',
        GameMode.rescue: '3 words given · no limit',
        GameMode.liar: 'one colour lies per row · no limit',
        GameMode.blind: 'only counts, no tile colours',
        GameMode.equations: 'find the true equation',
        GameMode.mastermind: 'the word dodges · no limit',
        GameMode.blitz: 'words against the clock',
      },
    );
  });

  testWidgets(
    'game modes: shared letters are a dot slider, 0 to 30%, low to high, '
    'its stop saying what it means',
    (tester) async {
      await open(tester, GameMode.quartet);
      final slider = tester.widget<DotSlider<int>>(
        find.byKey(const ValueKey('share-slider')),
      );
      expect([for (final i in slider.items) i.$1], [0, 5, 10, 15, 20, 25, 30]);
      expect(slider.items.first.$3, 'never a shared letter');
      expect(slider.items.last.$3, 'may share a letter');
      expect(slider.selected, 10);
      expect(find.byType(StepperChoice<int>), findsNothing);
      // the thumb is ringed by the sheet's own surface
      final thumb = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('slider-shared letters-thumb')),
      );
      final ctx = tester.element(find.byKey(const ValueKey('share-slider')));
      expect(
        (thumb.decoration as BoxDecoration).boxShadow!.single.color,
        Theme.of(ctx).colorScheme.surface,
      );
      // a tap on the last dot is the most, 30%
      await tester.tap(
        find.byKey(const ValueKey('slider-shared letters-dot-6')),
      );
      await tester.pumpAndSettle();
      expect(appState.share, 30);
      await tester.tap(
        find.byKey(const ValueKey('slider-shared letters-dot-0')),
      );
      await tester.pumpAndSettle();
      expect(appState.share, 0);
      expect(find.text('never a shared letter'), findsOneWidget);
    },
  );

  testWidgets('game modes: mastermind has the pool choice, no draw, no helper '
      'and no diy', (tester) async {
    await open(tester, GameMode.mastermind);
    expect(find.byKey(const ValueKey('largest-choice')), findsOneWidget);
    expect(find.byKey(const ValueKey('mastermind-matrix')), findsOneWidget);
    expect(find.byKey(const ValueKey('draw-stepper')), findsNothing);
    expect(find.byKey(const ValueKey('helper-fade')), findsNothing);
    expect(find.byKey(const ValueKey('settings-diy')), findsNothing);
    expect(find.byKey(const ValueKey('settings-play')), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('largest-choice')),
        matching: find.byTooltip('next'),
      ),
    );
    await tester.pumpAndSettle();
    expect(appState.mastermindLargest, isTrue);
  });

  testWidgets("game modes: blind has colour logic in the helper's place", (
    tester,
  ) async {
    await open(tester, GameMode.blind);
    expect(find.byKey(const ValueKey('assist-choice')), findsOneWidget);
    expect(find.byKey(const ValueKey('helper-fade')), findsNothing);
    final was = appState.blindAssist;
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('assist-choice')),
        matching: find.byTooltip('next'),
      ),
    );
    await tester.pumpAndSettle();
    expect(appState.blindAssist, !was);
  });

  testWidgets('game modes: in classic there is no shared-letters setting', (
    tester,
  ) async {
    await open(tester, GameMode.classic);
    expect(find.text('shared letters'), findsNothing);
    expect(find.byKey(const ValueKey('share-slider')), findsNothing);
  });

  testWidgets(
    'game modes: geography (themed) has a swiper for the draw, no theme choice',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await appState.load();
      appState.setup(lang: 'en', length: 5, mode: GameMode.themed);
      await tester.pumpWidget(const LexodleApp());
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('game modes'));
      await tester.pumpAndSettle();
      // the word draw swiper takes the places' values; no answers chips
      expect(find.byKey(const ValueKey('draw-stepper-themed')), findsOneWidget);
      expect(find.text('well known'), findsWidgets);
      expect(find.text('answers'), findsNothing);
      expect(find.text('shared letters'), findsNothing);
      // the themes are hidden for now: geography is the only one, and it plays
      expect(find.byKey(const ValueKey('theme-stepper')), findsNothing);
      expect(find.byKey(const ValueKey('mythology-stepper')), findsNothing);
      expect(find.text('upcoming feature'), findsNothing);
      expect(find.text('geography'), findsWidgets);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const ValueKey('settings-play')))
            .onPressed,
        isNotNull,
      );
    },
  );
}
