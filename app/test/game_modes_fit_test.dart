// The game modes popup fits a normal phone without scrolling in every mode
// (#379): it is opened as the app opens it (a sheet under the top bar, between
// Android's status bar and gesture handle, in the app's own font) at 360x640
// and 360x720, and its list has nothing to scroll.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/game_modes_dialog.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/routes.dart';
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
    appState.lex.veteran = true;
  });

  Future<(double, double)> extentOf(
    WidgetTester tester,
    Size size,
    GameMode m,
  ) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(
      top: systemBarTop,
      bottom: systemBarBottom,
    );
    addTearDown(tester.view.reset);
    appState.setup(lang: 'en', length: 5, mode: m);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        onGenerateRoute: onGenerateRoute,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                key: const ValueKey('open'),
                onPressed: () =>
                    Navigator.of(context).pushNamed(Routes.gameModes),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.pumpAndSettle();
    expect(find.byType(GameModesDialog), findsOneWidget);
    final body = find.descendant(
      of: find.byType(GameModesDialog),
      matching: find.byType(Scrollable),
    );
    final state = tester.state<ScrollableState>(body.first);
    // the room left under the last row (the list's 12 bottom padding aside)
    final room =
        tester.getRect(body.first).bottom -
        12 -
        tester.getRect(find.byKey(const ValueKey('settings-play'))).bottom;
    return (state.position.maxScrollExtent, room);
  }

  for (final size in const [Size(360, 640), Size(360, 720)]) {
    for (final m in GameMode.loopFor('en')) {
      testWidgets('the popup in ${m.label} fits '
          '${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        final (extent, room) = await extentOf(tester, size, m);
        // ignore: avoid_print
        print('fit ${m.label} ${size.height.toInt()}: room $room');
        expect(extent, 0, reason: '${m.label} scrolls by $extent dp');
      });
    }
  }
}
