import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/store.dart';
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
    expect(appState.squish, isTrue);
    appState.setContrast(true);
    appState.setTextSize(3);
    appState.setSquish(false);
    expect(appState.textScale, AppState.textScales[3]);
    final p = await SharedPreferences.getInstance();
    expect(p.getBool('contrast'), isTrue);
    expect(p.getInt('textSize'), 3);
    expect(p.getBool('squish'), isFalse);
    appState.setContrast(false);
    appState.setTextSize(1);
    appState.setSquish(true);
    await appState.load();
    expect(appState.contrast, isFalse);
    expect(appState.squish, isTrue);
  });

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
      expect(s.surface, b == Brightness.dark ? Colors.black : Colors.white);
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
}
