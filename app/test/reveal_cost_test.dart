// What a reveal costs when several boards turn at once: the ringed letters of
// the split keys are images by then, not nine blurs each at every frame, and a
// turning tile is built as it starts and as it changes face, not at each frame.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/flip_reveal.dart';
import 'package:lexodle/keyboard.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/multi_game.dart';
import 'package:lexodle/tiles/still.dart';
import 'package:lexodle/ui.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);
  setUp(() {
    StillTiles.instance.reset();
    StillTiles.images = true;
    Flips.instant = false;
  });
  tearDown(() {
    StillTiles.images = false;
    Flips.instant = true;
  });

  /// A frame, and the real time an image takes to come.
  Future<void> frame(WidgetTester t) async {
    await t.pump(const Duration(milliseconds: 16));
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2)),
    );
  }

  Future<void> frames(WidgetTester t, int n) async {
    for (var i = 0; i < n; i++) {
      await frame(t);
    }
  }

  /// How many letters of the keyboard are images, and how many are still drawn
  /// blur by blur.
  (int, int) ringed(WidgetTester t) {
    var images = 0, blurred = 0;
    bool count(Symbol method, List<dynamic> _) {
      if (method == #drawImageRect) images++;
      if (method == #drawPicture) blurred++;
      return true;
    }

    expect(find.byType(LetterKeyboard), paints..everything(count));
    for (final p in t.renderObjectList<RenderParagraph>(
      find.descendant(
        of: find.byType(LetterKeyboard),
        matching: find.byType(RichText),
      ),
    )) {
      final blurs = p.text.style?.shadows ?? const [];
      if (blurs.isNotEmpty && p.parent is! RenderStillText) blurred++;
    }
    return (images, blurred);
  }

  for (final (mode, answers, tiles) in [
    (GameMode.duo, ['crane', 'bulky'], 10),
    (GameMode.quartet, ['crane', 'bulky', 'fight', 'pouch'], 20),
  ]) {
    testWidgets('a reveal of ${mode.name} blurs no key at every frame and '
        'builds no tile at every frame', (t) async {
      t.view.physicalSize = const Size(1080, 2340);
      t.view.devicePixelRatio = 2.625;
      addTearDown(t.view.reset);
      SharedPreferences.setMockInitialValues({'seenHowTo': true});
      await appState.load();
      appState.setup(lang: 'en', length: 5, tries: 7, mode: mode);
      final bank = (await t.runAsync(
        () async => WordBank.load(
          (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
        ),
      ))!;
      await t.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: MultiGamePage(
            bank: bank,
            practice: true,
            daily: DailyMulti('2026-01-02', mode, answers),
            clock: () => Duration.zero,
          ),
        ),
      );
      Future<void> type(String word) async {
        for (final ch in word.split('')) {
          await t.sendKeyEvent(
            LogicalKeyboardKey(ch.codeUnitAt(0)),
            character: ch,
          );
          await frames(t, 2);
        }
      }

      await type('stare');
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await frames(t, 60);
      await type('moist');
      await frames(t, 30);
      final (before, slow) = ringed(t);
      expect(before, greaterThan(2));
      expect(slow, 0, reason: 'a ringed letter at rest is still blurred');

      var built = 0;
      debugOnRebuildDirtyWidget = (e, _) {
        if (e.widget is MarkTile) built++;
      };
      var blurred = 0;
      try {
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        for (var i = 0; i < 30; i++) {
          await frame(t);
          blurred += ringed(t).$2;
        }
      } finally {
        debugOnRebuildDirtyWidget = null;
      }
      // (as it starts, as it changes face, at its end, and the row typed next)
      expect(built, lessThanOrEqualTo(tiles * 6));
      // (a key that has just become a split one, until its image comes)
      expect(blurred, lessThan(30));
      expect(ringed(t).$2, 0);

      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 5));
    });
  }

  testWidgets('the image of a ringed letter is what its blurs were', (t) async {
    t.view.physicalSize = const Size(1080, 1000);
    t.view.devicePixelRatio = 2.625;
    addTearDown(t.view.reset);
    final key = GlobalKey();
    Future<Uint8List> pixels({required bool images}) async {
      StillTiles.images = images;
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: Scaffold(
            body: RepaintBoundary(
              key: key,
              child: LetterKeyboard(
                letters: 'qwertyuiopasdfghjklzxcvbnm'.split('').toSet(),
                halves: true,
                quadMarks: const {
                  'q': [Mark.correct, Mark.present],
                  'g': [Mark.absent, Mark.correct],
                  'm': [Mark.present, Mark.absent],
                },
                onLetter: (_) {},
                onEnter: () {},
                onBack: () {},
              ),
            ),
          ),
        ),
      );
      await frames(t, 30);
      final (fast, slow) = ringed(t);
      expect(images ? slow : fast, 0);
      expect(images ? fast : slow, greaterThan(2));
      final box =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      return (await t.runAsync(() async {
        final image = await box.toImage(pixelRatio: 2.625);
        final data = (await image.toByteData())!;
        image.dispose();
        return data.buffer.asUint8List();
      }))!;
    }

    final drawn = await pixels(images: false);
    final kept = await pixels(images: true);
    expect(kept.length, drawn.length);
    var most = 0;
    for (var i = 0; i < drawn.length; i++) {
      final d = (drawn[i] - kept[i]).abs();
      if (d > most) most = d;
    }
    // (each colour of a pixel, of 255)
    expect(most, lessThanOrEqualTo(6));
  });
}
