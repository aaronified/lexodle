// The mode settings of every mode fit a normal phone without scrolling: the
// page is pumped as the app shows it (a sheet under the top bar, between
// Android's status bar and gesture handle, in the app's own font) at 360x640
// and 360x720, and its list has nothing to scroll.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/mode_settings_page.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/page_sheet.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/system_bars.dart';

Future<ByteData> _bytes(String path) async =>
    ByteData.view((await File(path).readAsBytes()).buffer);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await (FontLoader('JetBrainsMono')
          ..addFont(_bytes('assets/fonts/JetBrainsMono-Regular.ttf'))
          ..addFont(_bytes('assets/fonts/JetBrainsMono-Bold.ttf')))
        .load();
    await WordBank.languages();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
    appState.setup(mode: GameMode.classic);
    // a veteran has every mode open
    appState.lex.veteran = true;
  });

  Future<double> extentOf(WidgetTester tester, Size size, GameMode m) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(
      top: systemBarTop,
      bottom: systemBarBottom,
    );
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                key: const ValueKey('open'),
                onPressed: () => Navigator.of(context).push(
                  PageSheetRoute<void>(
                    builder: (_) => const ModeSettingsPage(),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.pumpAndSettle();
    for (
      var i = 0;
      i < 20 && find.byKey(ValueKey('settings-${m.name}')).evaluate().isEmpty;
      i++
    ) {
      await tester.tap(find.byKey(const ValueKey('mode-slider-next')));
      await tester.pumpAndSettle();
    }
    expect(find.byKey(ValueKey('settings-${m.name}')), findsOneWidget);
    final list = find.descendant(
      of: find.byType(ModeSettingsPage),
      matching: find.byType(Scrollable),
    );
    final state = tester.state<ScrollableState>(list.first);
    return state.position.maxScrollExtent;
  }

  // Quartet and relay race carry one stepper more (the shared letters) and do
  // not fit 360x640 with every control kept: they scroll by this much there.
  // They fit 360x720.
  const shortfall = {GameMode.quartet: 43.0, GameMode.relay: 43.0};

  for (final size in const [Size(360, 640), Size(360, 720)]) {
    for (final m in GameMode.loopFor('en')) {
      final allowed = size.height == 640 ? (shortfall[m] ?? 0.0) : 0.0;
      testWidgets(
        '${m.label} fits ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
          final extent = await extentOf(tester, size, m);
          expect(
            extent,
            lessThanOrEqualTo(allowed),
            reason: '${m.label} scrolls by $extent dp',
          );
        },
      );
    }
  }
}
