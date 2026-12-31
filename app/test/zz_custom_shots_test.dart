// Pictures of the real screens, for the owner. Delete before merging.
// OUT=/some/folder flutter test test/zz_custom_shots_test.dart writes raw RGBA
// files; W, H, LL (language) and THEME=light change what is drawn.
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/custom_game.dart';
import 'package:lexodle/custom_game_page.dart';
import 'package:lexodle/custom_mode.dart';
import 'package:lexodle/custom_words.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/tiles/still.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'support/fonts.dart';
import 'support/system_bars.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final env = Platform.environment;
  if (env['OUT'] == null) {
    test('no pictures asked for', () {});
    return;
  }
  final w = double.parse(env['W'] ?? '412'), h = double.parse(env['H'] ?? '860');
  const k = 2.0;
  final light = env['THEME'] == 'light';
  final lang = env['LL'] ?? 'en';
  setUpAll(() async { await loadAppFonts(); StillTiles.images = true; });

  Future<void> setup(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    t.view.physicalSize = Size(w, h) * k;
    t.view.devicePixelRatio = k;
    const bars = FakeViewPadding(top: systemBarTop * k, bottom: systemBarBottom * k);
    t.view.padding = bars; t.view.viewPadding = bars;
    addTearDown(t.view.reset);
    await appState.load();
    appState.progress.clear();
    appState.setup(lang: lang, length: 5);
    appState.lex.veteran = true;
  }
  ThemeData theme() => light ? buildTheme(Brightness.light) : buildTheme(Brightness.dark);
  Future<void> images(WidgetTester t) async { for (var i = 0; i < 12; i++) { await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5))); await t.pump(const Duration(milliseconds: 50)); } }
  Future<void> shot(WidgetTester t, String n) async {
    await t.runAsync(() async {
      final im = await (t.binding.renderViews.first.debugLayer! as OffsetLayer).toImage(Offset.zero & Size(w * k, h * k));
      final d = (await im.toByteData())!;
      File('${env['OUT']}/$n-${light ? 'light' : 'dark'}-${w.toInt()}-$lang.rgba')..createSync(recursive: true)..writeAsBytesSync(d.buffer.asUint8List());
      im.dispose();
    });
  }
  const modes = {
    'c': CustomMode(length: 4, targets: ['minerals'], rules: {CustomRule.liar, CustomRule.duo}),
    'a': CustomMode(rules: {CustomRule.quartet, CustomRule.limit, CustomRule.rescue}),
    'b': CustomMode(length: 8, targets: ['romance'], guesses: ['normal', 'romance'], rules: {CustomRule.trial, CustomRule.lockdown}),
  };
  for (final e in modes.entries) {
    testWidgets('builder ${e.key}', (t) async {
      await setup(t);
      appState.setCustomMode(0, e.value);
      await t.runAsync(() async => WordBank.load((await WordBank.languages()).firstWhere((l) => l.code == lang)));
      await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: theme(), darkTheme: theme(), onGenerateRoute: onGenerateRoute, home: const Scaffold()));
      t.state<NavigatorState>(find.byType(Navigator)).pushNamed(Routes.customModes);
      await t.pump(); await images(t); await images(t);
      await shot(t, 'builder-${e.key}-top');
      await t.drag(find.byKey(const ValueKey('custom-list')), const Offset(0, -900));
      await images(t);
      await shot(t, 'builder-${e.key}-end');
      await t.pumpWidget(const SizedBox());
    });
  }
  final games = <String, (CustomMode, CustomPuzzle, List<String>)>{
    for (final (n, m, p, g) in [
      ('quartet', const CustomMode(rules: {CustomRule.quartet, CustomRule.limit, CustomRule.rescue}), (['crane', 'moist', 'bulky', 'fudge'], ['peril', 'habit', 'windy']), ['crate', 'moist']),
      ('blindquartet', const CustomMode(rules: {CustomRule.quartet, CustomRule.blind, CustomRule.rescue}), (['crane', 'moist', 'bulky', 'fudge'], ['peril', 'habit', 'windy']), ['crate', 'moist']),
      ('blindquartet8', const CustomMode(length: 8, rules: {CustomRule.quartet, CustomRule.blind, CustomRule.rescue}), (['absolute', 'question', 'relation', 'treasure'], ['bungalow', 'kickback', 'dwelling']), ['creation']),
      ('blitz', const CustomMode(rules: {CustomRule.blitz}), (['crane', 'eight', 'their', 'round'], <String>[]), ['slate', 'crane', 'earth']),
      ('liarduo', const CustomMode(rules: {CustomRule.duo, CustomRule.liar}), (['crane', 'moist'], <String>[]), ['slate', 'crane', 'earth']),
      ('lockrescue', const CustomMode(rules: {CustomRule.lockdown, CustomRule.rescue, CustomRule.limit}), (['crane'], ['cloud', 'fight', 'jumpy']), ['cable']),
      ('over', const CustomMode(rules: {CustomRule.quartet, CustomRule.rescue, CustomRule.limit}), (['crane', 'moist', 'bulky', 'fudge'], ['peril', 'habit', 'windy']), ['crane', 'moist', 'bulky', 'fudge']),
      ('runover', const CustomMode(rules: {CustomRule.trial}), (['crane', 'eight', 'their', 'round'], <String>[]), ['crane', 'eight', 'their', 'zz']),
    ]) n: (m, CustomPuzzle(m, p.$1, 7, given: p.$2), g),
  };
  for (final e in games.entries) {
    testWidgets('game ${e.key}', (t) async {
      await setup(t);
      final (m, p, guesses) = e.value;
      final words = (await t.runAsync(() async => CustomWords.load((await WordBank.languages()).firstWhere((l) => l.code == 'en'), m)))!;
      var ms = 0;
      await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: theme(), darkTheme: theme(), onGenerateRoute: onGenerateRoute,
        home: CustomGamePage(words: words, mode: m, puzzle: p, random: Random(1), clock: () => Duration(milliseconds: ms))));
      await t.pumpAndSettle();
      for (final g in guesses) {
        for (final ch in g.split('')) { await t.sendKeyEvent(LogicalKeyboardKey(ch.codeUnitAt(0)), character: ch); ms += 300; await t.pump(const Duration(milliseconds: 16)); }
        if (g == 'zz') { ms += 200000; await t.pump(const Duration(seconds: 1)); break; }
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.pump(); await images(t); await t.pump(const Duration(seconds: 1)); await images(t);
      }
      await images(t);
      await t.pump(const Duration(seconds: 3)); await images(t);
      await shot(t, 'game-${e.key}');
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 40));
    });
  }
}
