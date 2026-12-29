import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/flip_reveal.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/sounds.dart';
import 'package:lexodle/store.dart';
import 'package:lexodle/tiles/ids.dart';
import 'package:lexodle/tiles/unlock.dart';
import 'package:lexodle/ui.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final (style, slug) in [(0, 'plain'), (8, 'riso_halftone')]) {
    testWidgets('blind, $slug: every colour given or taken off by a tap turns '
        'and sounds, the reveal stays the plain one', (tester) async {
      Flips.instant = false;
      final played = <String>[];
      Sounds.onPlay = played.add;
      addTearDown(() {
        Flips.instant = true;
        Sounds.onPlay = null;
        appState
          ..tileStyle = 0
          ..ach = {};
      });
      SharedPreferences.setMockInitialValues({'seenHowTo': true});
      await tester.binding.setSurfaceSize(const Size(420, 1700));
      await appState.load();
      appState.setup(lang: 'en', length: 5, mode: GameMode.blind);
      if (style != 0) {
        final u = styleUnlocks[style]!;
        appState.achOf('en')[u.$1] = AchState(times: u.$2 + 1);
      }
      appState.tileTexture = noTexture;
      appState.setTileStyle(style);
      final bank = (await tester.runAsync(
        () async => WordBank.load(
          (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
        ),
      ))!;
      await tester.pumpWidget(
        MaterialApp(
          home: GamePage(
            bank: bank,
            mode: GameMode.blind,
            practice: true,
            daily: const Daily('', 'prism', length: 5, tries: 6),
          ),
          onGenerateRoute: onGenerateRoute,
        ),
      );
      await tester.pump();
      for (final ch in 'trips'.split('')) {
        await tester.sendKeyEvent(
          LogicalKeyboardKey(ch.codeUnitAt(0)),
          character: ch,
        );
        await tester.pump();
      }
      played.clear();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 25));
      }
      expect(
        played.where(
          (s) => s.startsWith('tile_') && !s.startsWith('tile_plain'),
        ),
        style == 0 ? isEmpty : isNot(contains(startsWith('tile_${slug}_'))),
      );
      final tile = find.byKey(const ValueKey('tile-0-0'));
      Mark? mark() => tester.widget<MarkTile>(tile).mark;
      for (final (want, sound) in [
        (Mark.absent, 'x'),
        (Mark.present, 'y'),
        (Mark.correct, 'g'),
        (null, 'off'),
      ]) {
        played.clear();
        await tester.tap(tile);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 40));
        expect(tester.hasRunningAnimations, isTrue, reason: sound);
        await tester.pump(const Duration(milliseconds: 150));
        expect(mark(), want);
        expect(played, contains('tile_${slug}_${sound}_q'));
        await tester.pump(const Duration(seconds: 1));
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });
  }
}
