import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/mode_settings_page.dart';
import 'package:lexodle/modes.dart';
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
    // a veteran: every mode open, so every sharer is named
    expect(
      sharedNote(GameMode.classic),
      'the word length is one setting for every word mode, the tries one for '
      'classic, quartet, relay race and geography: a change here changes '
      'them there too',
    );
    expect(
      sharedNote(GameMode.quartet),
      endsWith(
        'the shared letters one for quartet and relay race: a change here '
        'changes them there too',
      ),
    );
    expect(sharedNote(GameMode.blind), startsWith('the word length is one'));
    expect(
      helperOffNote(GameMode.themed),
      'not shown in geography: the helper is for classic and lockdown',
    );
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
