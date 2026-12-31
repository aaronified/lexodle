import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/backup.dart';
import 'package:lexodle/flip_reveal.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/sounds.dart';
import 'package:lexodle/store.dart';
import 'package:lexodle/tiles/draw.dart';
import 'package:lexodle/tiles/ids.dart';
import 'package:lexodle/tiles/look.dart';
import 'package:lexodle/tiles/unlock.dart';
import 'package:lexodle/tiles/view.dart';
import 'package:lexodle/ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('a player who never chose a font gets Libron', () async {
    SharedPreferences.setMockInitialValues({});
    final s = AppState();
    await s.load();
    expect(s.tileFont, 'libron');
  });

  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    appState
      ..tileStyle = 0
      ..tileTexture = noTexture
      ..tileFont = defaultTileFont
      ..supporter = false
      ..tilesOwned = {}
      ..ach = {};
  });

  /// Gives [l] the level [u] asks for.
  void earn(TileUnlock u, [String l = 'en']) =>
      appState.achOf(l)[u.$1] = AchState(times: u.$2 + 1);

  test('each unlock is an achievement level, and each opens one thing', () {
    final all = [...styleUnlocks.values, ...textureUnlocks.values];
    expect(styleUnlocks.length, tileStyleNames.length - 1);
    expect(textureUnlocks.keys, tileTextureNames.skip(1));
    expect(all.toSet().length, all.length);
    for (final u in all) {
      final a = achievementById(u.$1);
      expect(a, isNotNull, reason: u.$1);
      expect(u.$2, lessThan(a!.count), reason: u.$1);
    }
    int target(TileUnlock u) => unlockAchievement(u)!.target;
    expect(target(styleUnlocks[7]!), 3);
    expect(target(styleUnlocks[5]!), 2);
    expect(target(styleUnlocks[14]!), 10);
    expect(target(styleUnlocks[6]!), 5);
    expect(target(textureUnlocks['brushed metal']!), 10);
  });

  test('earned in any language opens it, a level below does not', () {
    expect(styleOpen(7, play: false), isFalse);
    appState.achOf('de')['quick'] = AchState(times: 1);
    expect(styleOpen(7, play: false), isFalse);
    earn(styleUnlocks[7]!, 'de');
    expect(styleOpen(7, play: false), isTrue);
    expect(styleOpen(0, play: false), isTrue);
    expect(textureOpen(noTexture, play: true), isTrue);
  });

  test('the Play version needs the purchase, which grants four at once', () {
    earn(styleUnlocks[1]!);
    expect(styleOpen(1, play: true), isFalse);
    expect(styleOpen(21, play: true), isFalse);
    appState.supporter = true;
    expect(styleOpen(1, play: true), isTrue);
    expect(styleOpen(21, play: true), isTrue);
    expect(styleOpen(22, play: true), isTrue);
    expect(textureOpen('cotton', play: true), isTrue);
    expect(textureOpen('linen', play: true), isTrue);
    expect(textureOpen('wool', play: true), isFalse);
    // the GitHub version grants nothing for it
    expect(styleOpen(21, play: false), isFalse);
  });

  test('a choice that is not open is kept and drawn plain', () {
    appState.setTileTexture('denim');
    expect(tileLook.bare, isTrue);
    earn(textureUnlocks['denim']!);
    expect(tileLook.texture, 'denim');
    expect(tileLook.sound(Mark.correct, quick: false), 'tile_denim_g');
    expect(tileLook.sound(null, quick: true), 'tile_denim_off_q');
  });

  test('the look is kept, and goes into a backup', () async {
    final s = AppState();
    await s.load();
    s
      ..setTileStyle(12)
      ..setTileTexture('brushed metal')
      ..setTileFont('nunito')
      ..setSupporter(true);
    final again = AppState();
    await again.load();
    expect(again.tileStyle, 12);
    expect(again.tileTexture, 'brushed metal');
    expect(again.tileFont, 'nunito');
    expect(again.supporter, isTrue);
    final b = parseBackup(backupToText(s));
    expect(b.settings['tileStyle'], 12);
    expect(b.settings['tileTexture'], 'brushed metal');
    expect(b.settings['tileFont'], 'nunito');
    expect(b.settings.containsKey('supporter'), isFalse);
  });

  test('a chosen font is the whole theme\'s, Fira Sans and JetBrains Mono behind it', () {
    final libron = buildTheme(Brightness.dark).textTheme.bodyMedium!;
    expect(libron.fontFamily, 'TileLibron');
    expect(libron.fontFamilyFallback, ['TileFira', 'JetBrainsMono']);
    final own = buildTheme(
      Brightness.dark,
      font: 'JetBrainsMono',
    ).textTheme.bodyMedium!;
    expect(own.fontFamily, 'JetBrainsMono');
    expect(own.fontFamilyFallback, isNull);
    final t = buildTheme(Brightness.dark, font: 'TileNunito');
    for (final style in [
      t.textTheme.bodyMedium!,
      t.appBarTheme.titleTextStyle!,
    ]) {
      expect(style.fontFamily, 'TileNunito');
      expect(style.fontFamilyFallback, ['TileFira', 'JetBrainsMono']);
    }
  });

  test('svg paths are read as written', () {
    final p = svg('M10 10H90V90Q50 100 10 90Z');
    expect(p.getBounds().left, 10);
    expect(p.getBounds().right, 90);
    final ring = svg('M50 10.5a37.5 37.5 0 1 1-.1 0z');
    expect(ring.computeMetrics().first.length, closeTo(2 * 3.1416 * 37.5, 1));
  });

  testWidgets('every sound asked for is bundled', (tester) async {
    final looks = [
      'plain',
      ...tileStyleNames.skip(1),
      ...tileTextureNames.skip(1),
    ];
    final missing = <String>[];
    await tester.runAsync(() async {
      for (final look in looks) {
        for (final c in [
          if (look != 'plain') ...['g', 'y', 'x'],
          'g_q',
          'y_q',
          'x_q',
          'off_q',
        ]) {
          final name = 'tile_${look.replaceAll(' ', '_')}_$c';
          try {
            await DefaultAssetBundle.of(tester.binding.rootElement!)
                .load('assets/sounds/$name.wav');
          } catch (_) {
            missing.add(name);
          }
        }
      }
    });
    expect(missing, isEmpty);
  });

  testWidgets('a colour taken off by hand flips and sounds', (tester) async {
    Flips.instant = false;
    final played = <String>[];
    Sounds.onPlay = played.add;
    addTearDown(() {
      Flips.instant = true;
      Sounds.onPlay = null;
    });
    earn(textureUnlocks['cotton']!);
    appState.setTileTexture('cotton');
    Widget tile(Mark? mark) => MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Center(
        child: FlipReveal(
          value: mark,
          duration: Flips.quick,
          markOf: (v) => v as Mark?,
          sounding: true,
          builder: (context, v) => MarkTile('a', mark: v as Mark?, size: 48),
        ),
      ),
    );
    await tester.pumpWidget(tile(Mark.correct));
    expect(find.byType(StyledTile), findsOneWidget);
    await tester.pumpWidget(tile(null));
    expect(played, ['tile_cotton_off_q']);
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpAndSettle();
    expect(find.text('a'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
