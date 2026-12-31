// Every font the player can choose, at the largest text on a 360 dp phone: the
// home, a game in each mode with its keyboard and end panel, the settings and
// the tiles page draw with nothing overflowing.
//
// LEXODLE_FONT_SHOTS=<folder> also writes each screen there as a PNG.
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/multi_game.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/tiles/ids.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fonts.dart';

final _shots = Platform.environment['LEXODLE_FONT_SHOTS'];
const _shot = ValueKey('shot');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  Future<WordBank> setup(WidgetTester tester, String font, int size) async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    tester.view
      ..physicalSize = const Size(360, 740)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await appState.load();
    appState.lex.veteran = true;
    appState.setTileFont(font);
    appState.setTextSize(size);
    return (await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    ))!;
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pumpAndSettle();
  }

  /// The app's own theme and text size around [home].
  Future<void> show(WidgetTester tester, Widget home) async {
    final font = tileFonts[appState.tileFont]!;
    final scale = appState.textScale * font.scale;
    await tester.pumpWidget(
      RepaintBoundary(
        key: _shot,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.dark, font: font.family),
          onGenerateRoute: onGenerateRoute,
          builder: (context, child) => MediaQuery.withClampedTextScaling(
            minScaleFactor: scale,
            maxScaleFactor: scale,
            child: child!,
          ),
          home: home,
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> check(WidgetTester tester, String name) async {
    expect(tester.takeException(), isNull, reason: name);
    final dir = _shots;
    if (dir == null) return;
    await tester.runAsync(() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(_shot),
      );
      final image = await boundary.toImage();
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$dir/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  Future<void> type(WidgetTester tester, String word) async {
    for (final ch in word.split('')) {
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA, character: ch);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);
  }

  for (final font in tileFonts.keys) {
    for (final size in [1, 3]) {
      final tag = '$font-$size';
      testWidgets('the app opens on the home, $tag', (tester) async {
        await setup(tester, font, size);
        await tester.pumpWidget(
          const RepaintBoundary(key: _shot, child: LexodleApp()),
        );
        await settle(tester);
        await settle(tester);
        await check(tester, 'home-$tag');
      });
      testWidgets('settings and tiles, $tag', (tester) async {
        await setup(tester, font, size);
        await show(tester, const SizedBox());
        final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
        for (final route in [Routes.settings, Routes.tiles]) {
          nav.pushNamed(route);
          await settle(tester);
          await check(tester, '${route.substring(1)}-$tag');
          if (route == Routes.settings) {
            await tester.ensureVisible(
              find.byKey(const ValueKey('font-swiper')),
            );
            await settle(tester);
            await check(tester, 'settings-font-$tag');
          }
          nav.popUntil((r) => r.isFirst);
          await settle(tester);
        }
      });

      for (final mode in GameMode.standard) {
        testWidgets('a ${mode.name} game, $tag', (tester) async {
          final bank = await setup(tester, font, size);
          appState.setup(lang: 'en', length: 5, tries: 6, mode: mode);
          final multi = mode == GameMode.quartet || mode == GameMode.relay;
          await show(
            tester,
            multi
                ? MultiGamePage(bank: bank, random: Random(7))
                : GamePage(bank: bank, random: Random(7)),
          );
          await check(tester, 'game-${mode.name}-$tag');
          if (mode == GameMode.classic) {
            // to the end, for the panel
            for (final w in bank.guessable(5).take(6)) {
              await type(tester, w);
            }
            await check(tester, 'end-$tag');
          }
        });
      }
    }
  }
}
