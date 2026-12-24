import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/backup.dart';
import 'package:lexodle/colour_vision.dart';
import 'package:lexodle/l10n/tr.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/store.dart';
import 'package:lexodle/tonal.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'seenHowTo': true,
      'dailyIntroSeen': true,
    });
  });

  test('high contrast, text size and squish are kept and come back', () async {
    await appState.load();
    expect(appState.contrast, isFalse);
    expect(appState.textSize, 1);
    expect(appState.squishIn(GameMode.quartet), isTrue);
    appState.setContrast(true);
    appState.setTextSize(3);
    appState.setSquishIn(GameMode.quartet, false);
    expect(appState.textScale, AppState.textScales[3]);
    final p = await SharedPreferences.getInstance();
    expect(p.getBool('contrast'), isTrue);
    expect(p.getInt('textSize'), 3);
    expect(p.getStringList('squishModes'), ['relay']);
    appState.setContrast(false);
    appState.setTextSize(1);
    appState.setSquishIn(GameMode.quartet, true);
    await appState.load();
    expect(appState.contrast, isFalse);
    expect(appState.squishIn(GameMode.quartet), isTrue);
  });

  test('settings kept by the version before are carried over', () async {
    SharedPreferences.setMockInitialValues({
      'seenHowTo': true,
      // system, with the true black switch on
      'theme': ThemeMode.system.index,
      'black': true,
      'colourBlind': true,
      'squish': false,
    });
    var s = AppState();
    await s.load();
    expect(s.themeChoice, ThemeChoice.black);
    expect(s.colourVision, ColourVision.deuteranopia);
    expect(s.squishModes, isEmpty);
    // with squish on (or never touched), the two boards modes keep it
    SharedPreferences.setMockInitialValues({'seenHowTo': true, 'squish': true});
    s = AppState();
    await s.load();
    expect(s.squishModes, {GameMode.quartet, GameMode.relay});
    expect(s.colourVision, ColourVision.off);
  });

  test('the two languages are linked for a player whose two match', () async {
    // past the first run, its words not the app's language: apart
    SharedPreferences.setMockInitialValues({
      'firstRunStage': AppState.firstRunDoneStage,
      'uiLang': 'en',
      'lang': 'fr',
    });
    var s = AppState();
    await s.load();
    expect(s.langsLinked, isFalse);
    // a new player is linked until the first run is over
    SharedPreferences.setMockInitialValues({'uiLang': 'en', 'lang': 'fr'});
    s = AppState();
    await s.load();
    expect(s.langsLinked, isTrue);
    s.setFirstRunStage(AppState.firstRunDoneStage);
    expect(s.langsLinked, isFalse);
    applyUiLang(null);
  });

  test(
    'the new settings go through a backup, and an old one is read',
    () async {
      await appState.load();
      appState.squishModes
        ..clear()
        ..addAll([GameMode.quartet, GameMode.relay]);
      appState.setThemeChoice(ThemeChoice.black);
      appState.setColourVision(ColourVision.tritanopia);
      appState.setSquishIn(GameMode.classic, true);
      appState.setSquishIn(GameMode.relay, false);
      appState.setLangsLinked(false);
      final b = parseBackup(backupToText(appState));
      void restore(Map<String, Object> settings) => appState.restore(
        settings: settings,
        stats: b.stats,
        ach: b.achievements,
      );
      appState.setThemeChoice(ThemeChoice.light);
      appState.setColourVision(ColourVision.off);
      appState.setSquishIn(GameMode.classic, false);
      appState.setLangsLinked(true);
      restore(b.settings);
      void same() {
        expect(appState.themeChoice, ThemeChoice.black);
        expect(appState.colourVision, ColourVision.tritanopia);
        expect(appState.squishModes, {GameMode.classic, GameMode.quartet});
        expect(appState.langsLinked, isFalse);
      }

      same();
      // and it is saved
      await appState.load();
      same();
      // a backup from before them: its black and its colour-blind tiles are
      // carried over, and the rest stays
      restore({
        'theme': ThemeMode.system.index,
        'black': true,
        'colourBlind': true,
      });
      expect(appState.themeChoice, ThemeChoice.black);
      expect(appState.colourVision, ColourVision.deuteranopia);
      expect(appState.squishModes, {GameMode.classic, GameMode.quartet});
      expect(appState.langsLinked, isFalse);
      appState.setThemeChoice(ThemeChoice.system);
      appState.setColourVision(ColourVision.off);
      appState.setLangsLinked(true);
      appState.setSquishIn(GameMode.classic, false);
      appState.setSquishIn(GameMode.relay, true);
    },
  );

  test('a text size out of range is kept in range', () async {
    await appState.load();
    appState.setTextSize(99);
    expect(appState.textSize, AppState.textScales.length - 1);
    appState.setTextSize(-4);
    expect(appState.textSize, 0);
    appState.setTextSize(1);
  });

  test('high contrast gives pure ground and full-strength text', () {
    for (final b in [Brightness.light, Brightness.dark]) {
      final t = buildTheme(b, contrast: true);
      final s = t.colorScheme;
      expect(s.onSurface, b == Brightness.dark ? Colors.white : Colors.black);
      // dark high contrast keeps the dark ground: pure black is the black theme
      expect(
        s.surface,
        b == Brightness.dark ? Tonal.neutral(15) : Colors.white,
      );
      if (b == Brightness.dark) {
        expect(
          buildTheme(b, contrast: true, black: true).colorScheme.surface,
          Colors.black,
        );
      }
      expect(s.onSurfaceVariant, s.onSurface);
    }
  });

  testWidgets('the text size chosen scales the text of the whole app', (
    tester,
  ) async {
    await appState.load();
    appState.setTextSize(3);
    addTearDown(() => appState.setTextSize(1));
    await tester.pumpWidget(const LexodleApp(initialRoute: Routes.settings));
    await tester.pumpAndSettle();
    final ctx = tester.element(find.text('settings').first);
    expect(MediaQuery.textScalerOf(ctx).scale(10), 10 * AppState.textScales[3]);
  });

  testWidgets('the switches and the text size track in settings change them', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    await appState.load();
    addTearDown(() {
      appState.setContrast(false);
      appState.setTextSize(1);
      appState.setSquishIn(GameMode.quartet, true);
    });
    await tester.pumpWidget(const LexodleApp(initialRoute: Routes.settings));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('contrast-switch')));
    await tester.pump();
    expect(appState.contrast, isTrue);
    await tester.tap(find.byKey(const ValueKey('textsize-2')));
    await tester.pump();
    expect(appState.textSize, 2);
    await tester.tap(find.byKey(const ValueKey('settings-row-squish')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('squish-switch-quartet')));
    await tester.pumpAndSettle();
    expect(appState.squishIn(GameMode.quartet), isFalse);
    expect(tester.takeException(), isNull);
  });
}
