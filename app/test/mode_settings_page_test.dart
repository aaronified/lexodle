import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/mode_settings_page.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/stepper_choice.dart';
import 'package:lexodle/ui_kit.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
    appState.setup(mode: GameMode.classic);
    // a veteran has every mode open and known
    appState.lex.veteran = true;
  });

  Future<void> show(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    await tester.pumpWidget(const MaterialApp(home: ModeSettingsPage()));
    await tester.pump();
  }

  testWidgets('one button opens the note and the daily settings', (
    tester,
  ) async {
    await show(tester);
    // not on the page itself
    expect(find.byKey(const ValueKey('daily-row-classic')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('mode-settings-daily-info')));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'these settings change free play only: the daily never changes. '
        'it is the same for everyone, and always uses:',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('daily-row-classic')), findsOneWidget);
    expect(find.byKey(const ValueKey('daily-row-lockdown')), findsOneWidget);
    expect(find.text('5 letters, 6 tries'), findsWidgets);
    expect(find.text('5 letters, 6 tries, 5 hearts'), findsOneWidget);
    expect(find.text('8 tiles, 5 tries'), findsOneWidget);
  });

  test('the shared note says what else a change changes', () {
    // a veteran: every mode open, so the tries are shared too
    const length = 'same length: all word modes';
    const tries = 'tries: classic, duo, quartet, relay race, geography';
    expect(sharedNote(GameMode.classic), '$length · $tries');
    expect(
      sharedNote(GameMode.quartet),
      '$length · $tries · letters: duo, quartet, relay race',
    );
    expect(sharedNote(GameMode.blind), length);
    expect(helperOffNote(GameMode.themed), 'classic + lockdown only');
  });

  testWidgets('quartet says in one line that it has no helper', (tester) async {
    await show(tester);
    await tester.tap(find.byKey(const ValueKey('mode-slider-next')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('mode-slider-next')));
    await tester.pump();
    expect(find.byKey(const ValueKey('settings-quartet')), findsOneWidget);
    expect(find.text('helper · classic + lockdown only'), findsOneWidget);
    expect(find.byKey(const ValueKey('helper-stepper')), findsNothing);
  });

  testWidgets('shared letters are a dot slider, 0 to 30%, low to high', (
    tester,
  ) async {
    appState.setup(share: 10);
    await show(tester);
    await tester.tap(find.byKey(const ValueKey('mode-slider-next')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('mode-slider-next')));
    await tester.pump();
    expect(find.byKey(const ValueKey('settings-quartet')), findsOneWidget);
    final slider = tester.widget<DotSlider<int>>(
      find.byKey(const ValueKey('share-slider')),
    );
    expect([for (final i in slider.items) i.$1], [0, 5, 10, 15, 20, 25, 30]);
    expect(slider.title, 'shared letters');
    expect(slider.selected, 10);
    // the label line: the value and its hint, as mocked
    expect(find.text('10%'), findsOneWidget);
    expect(find.text('may share a letter'), findsOneWidget);
    expect(find.byType(StepperChoice<int>), findsNothing);
    await tester.tap(find.byKey(const ValueKey('slider-shared letters-dot-0')));
    await tester.pump();
    expect(appState.share, 0);
    expect(find.text('0%'), findsOneWidget);
    expect(find.text('never a shared letter'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('slider-shared letters-dot-6')));
    await tester.pump();
    expect(appState.share, 30);
  });

  testWidgets('the chosen cell is ringed, and the legend shows its colour', (
    tester,
  ) async {
    await tester.runAsync(WordBank.languages);
    await show(tester);
    await tester.pump();
    expect(find.byIcon(Icons.check), findsNothing);
    final cell = find.byKey(const ValueKey('difficulty-selected'));
    expect(cell, findsOneWidget);
    Color inner(Finder f) {
      final box = tester
          .widgetList<Container>(
            find.descendant(of: f, matching: find.byType(Container)),
          )
          .last;
      return (box.decoration! as BoxDecoration).color!;
    }

    expect(inner(find.byKey(const ValueKey('difficulty-swatch'))), inner(cell));
  });

  testWidgets('classic shows the shared note', (tester) async {
    await show(tester);
    expect(find.text(sharedNote(GameMode.classic)), findsOneWidget);
  });

  testWidgets('a mode that is not the current one is changed in place', (
    tester,
  ) async {
    await show(tester);
    // the mode slider moves along to the blind mode
    for (
      var i = 0;
      i < 20 && find.byKey(const ValueKey('settings-blind')).evaluate().isEmpty;
      i++
    ) {
      await tester.tap(find.byKey(const ValueKey('mode-slider-next')));
      await tester.pump();
    }
    expect(find.byKey(const ValueKey('settings-blind')), findsOneWidget);
    expect(find.byKey(const ValueKey('assist-choice')), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('draw-stepper')),
        matching: find.byTooltip('next'),
      ),
    );
    await tester.pumpAndSettle();
    expect(appState.drawOf(GameMode.blind), isNot(Draw.sigmoid));
    expect(appState.drawOf(GameMode.classic), Draw.sigmoid);
    expect(appState.mode, GameMode.classic);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('draws'), contains('blind'));
  });

  testWidgets('quartet and relay race say the tries they add, classic none', (
    tester,
  ) async {
    await show(tester);
    Future<void> goTo(String key) async {
      for (
        var i = 0;
        i < 20 && find.byKey(ValueKey(key)).evaluate().isEmpty;
        i++
      ) {
        await tester.tap(find.byKey(const ValueKey('mode-slider-next')));
        await tester.pump();
      }
      expect(find.byKey(ValueKey(key)), findsOneWidget);
    }

    await goTo('settings-quartet');
    expect(find.textContaining('+3 tries'), findsOneWidget);
    await goTo('settings-relay');
    expect(find.textContaining('+4 tries'), findsOneWidget);
    expect(find.textContaining('+3 tries'), findsNothing);
    await goTo('settings-classic');
    expect(find.textContaining('+'), findsNothing);
  });

  testWidgets('an opened mode is offered at once, a locked one is not', (
    tester,
  ) async {
    appState.lex.veteran = false;
    appState.stats.played = 0;
    await show(tester);
    expect(find.byKey(const ValueKey('mode-filter')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-classic')), findsOneWidget);
    expect(find.byKey(const ValueKey('daily-row-quartet')), findsNothing);
    expect(find.textContaining('times to change'), findsNothing);
  });
}
