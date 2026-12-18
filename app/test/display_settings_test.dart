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

  testWidgets('the switches and the text size track in settings change them', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    await appState.load();
    addTearDown(() {
      appState.setContrast(false);
      appState.setTextSize(1);
      appState.setSquish(true);
    });
    await tester.pumpWidget(const LexodleApp(initialRoute: Routes.settings));
    await tester.pumpAndSettle();
    for (final n in ['look', 'play', 'log', 'about']) {
      expect(find.byKey(ValueKey('settings-chip-$n')), findsOneWidget);
    }
    await tester.tap(find.byKey(const ValueKey('contrast-switch')));
    await tester.pump();
    expect(appState.contrast, isTrue);
    await tester.tap(find.byKey(const ValueKey('textsize-2')));
    await tester.pump();
    expect(appState.textSize, 2);
    await tester.tap(find.byKey(const ValueKey('squish-switch')));
    await tester.pump();
    expect(appState.squish, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('every chip scrolls the page to its section', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 800));
    await appState.load();
    await tester.pumpWidget(const LexodleApp(initialRoute: Routes.settings));
    await tester.pumpAndSettle();
    double offset() => tester
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byType(SingleChildScrollView),
                matching: find.byType(Scrollable),
              )
              .last,
        )
        .position
        .pixels;
    expect(offset(), 0);
    await tester.ensureVisible(
      find.byKey(const ValueKey('settings-chip-about')),
    );
    await tester.tap(find.byKey(const ValueKey('settings-chip-about')));
    await tester.pumpAndSettle();
    expect(offset(), greaterThan(300), reason: 'about is at the foot');
    await tester.ensureVisible(
      find.byKey(const ValueKey('settings-chip-play')),
    );
    await tester.tap(find.byKey(const ValueKey('settings-chip-play')));
    await tester.pumpAndSettle();
    expect(offset(), greaterThan(0));
    await tester.ensureVisible(
      find.byKey(const ValueKey('settings-chip-look')),
    );
    await tester.tap(find.byKey(const ValueKey('settings-chip-look')));
    await tester.pumpAndSettle();
    expect(offset(), 0);
  });

  testWidgets(
    'the chip tapped is the marked one, even for a short last section',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 800));
      await appState.load();
      await tester.pumpWidget(const LexodleApp(initialRoute: Routes.settings));
      await tester.pumpAndSettle();
      bool marked(String n) =>
          tester
              .widget<Text>(
                find.descendant(
                  of: find.byKey(ValueKey('settings-chip-$n')),
                  matching: find.text(n),
                ),
              )
              .style
              ?.fontWeight ==
          FontWeight.bold;
      expect(marked('look'), isTrue);
      await tester.ensureVisible(
        find.byKey(const ValueKey('settings-chip-about')),
      );
      await tester.tap(find.byKey(const ValueKey('settings-chip-about')));
      await tester.pumpAndSettle();
      expect(
        marked('about'),
        isTrue,
        reason: 'not stuck on an earlier section',
      );
      expect(marked('log'), isFalse);
      // a drag by hand gives the marking back to where the page is
      await tester.drag(
        find.byType(SingleChildScrollView).last,
        const Offset(0, 600),
      );
      await tester.pumpAndSettle();
      expect(marked('about'), isFalse);
    },
  );

  testWidgets('scrolled by hand to the foot, the last sections are marked '
      '(#336)', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 800));
    await appState.load();
    appState.lex.veteran = true; // support is on the page
    await tester.pumpWidget(const LexodleApp(initialRoute: Routes.settings));
    await tester.pumpAndSettle();
    String marked() => [
      for (final e
          in find
              .byWidgetPredicate(
                (w) =>
                    w.key is ValueKey<String> &&
                    (w.key! as ValueKey<String>).value.startsWith(
                      'settings-chip-',
                    ),
              )
              .evaluate())
        if (tester
                .widget<Text>(
                  find.descendant(
                    of: find.byWidget(e.widget),
                    matching: find.byType(Text),
                  ),
                )
                .style
                ?.fontWeight ==
            FontWeight.bold)
          (e.widget.key! as ValueKey<String>).value.substring(14),
    ].join(',');
    expect(marked(), 'look');
    final page = find.byType(SingleChildScrollView).last;
    // drag down the page in steps, as a reader does, all the way to the foot
    for (var i = 0; i < 40; i++) {
      await tester.drag(page, const Offset(0, -150));
      await tester.pumpAndSettle();
    }
    expect(marked(), 'about', reason: 'not stuck on log at the foot');
    // and back up a little: an earlier section takes the mark again
    await tester.drag(page, const Offset(0, 500));
    await tester.pumpAndSettle();
    expect(marked(), isNot('about'));
  });
}
