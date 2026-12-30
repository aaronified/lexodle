import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/l10n/tr.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/settings_page.dart';
import 'package:lexodle/tiles/font_support.dart';
import 'package:lexodle/tiles/ids.dart';
import 'package:lexodle/tiles/look.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The code points a TrueType file maps to a glyph (cmap formats 4 and 12).
Set<int> _cmap(String path) {
  final d = ByteData.sublistView(File(path).readAsBytesSync());
  final tables = d.getUint16(4);
  var cmap = 0;
  for (var i = 0; i < tables; i++) {
    final at = 12 + 16 * i;
    if (d.getUint32(at) == 0x636D6170) cmap = d.getUint32(at + 8); // 'cmap'
  }
  final out = <int>{};
  for (var i = 0; i < d.getUint16(cmap + 2); i++) {
    final s = cmap + d.getUint32(cmap + 8 + 8 * i);
    final format = d.getUint16(s);
    if (format == 12) {
      for (var g = 0; g < d.getUint32(s + 12); g++) {
        final at = s + 16 + 12 * g;
        for (var c = d.getUint32(at); c <= d.getUint32(at + 4); c++) {
          out.add(c);
        }
      }
    } else if (format == 4) {
      final n = d.getUint16(s + 6);
      for (var k = 0; k < n; k += 2) {
        final end = d.getUint16(s + 14 + k);
        final start = d.getUint16(s + 16 + n + k);
        final delta = d.getUint16(s + 16 + 2 * n + k);
        final ro = s + 16 + 3 * n + k;
        final offset = d.getUint16(ro);
        for (var c = start; c <= end && c < 0xFFFF; c++) {
          var glyph = (c + delta) & 0xFFFF;
          if (offset != 0) {
            final g = d.getUint16(ro + offset + 2 * (c - start));
            glyph = g == 0 ? 0 : (g + delta) & 0xFFFF;
          }
          if (glyph != 0) out.add(c);
        }
      }
    }
  }
  return out;
}

final _letter = RegExp(r'\p{L}', unicode: true);
final _greek = RegExp('[\u0370-\u03FF\u1F00-\u1FFF]');

/// The letters of [text], in both cases.
Set<int> _letters(String text) => {
  for (final s in [text, text.toUpperCase(), text.toLowerCase()])
    for (final r in s.runes)
      if (_letter.hasMatch(String.fromCharCode(r))) r,
};

/// Every letter each language needs: its words, its name and its interface.
/// Symbols and punctuation are not counted, and nor are the Greek letters of
/// the formulas in a language that is not written in Greek.
Map<String, Set<int>> _needed() {
  final names = <String, String>{
    for (final code
        in Directory('lib/l10n')
            .listSync()
            .map((f) => f.uri.pathSegments.last)
            .where((f) => f.startsWith('app_') && f.endsWith('.arb'))
            .map((f) => f.substring(4, f.length - 4)))
      code: uiLangNames[code] ?? '',
    for (final m in jsonDecode(
      File('assets/words/languages.json').readAsStringSync(),
    ) as List)
      m['code'] as String: m['name'] as String,
  };
  return {
    for (final MapEntry(key: code, value: name) in names.entries)
      code: () {
        final words = File('assets/words/$code.txt');
        final own = _letters(
          [
            name,
            if (words.existsSync())
              for (final line in words.readAsLinesSync())
                line.split('\t').first,
          ].join(' '),
        );
        final arb = File('lib/l10n/app_$code.arb');
        if (!arb.existsSync()) return own;
        final greek = own.any((r) => _greek.hasMatch(String.fromCharCode(r)));
        final ui = _letters(
          [
            for (final e in (jsonDecode(arb.readAsStringSync()) as Map).entries)
              if (!(e.key as String).startsWith('@') && e.value is String)
                e.value as String,
          ].join(' '),
        );
        return {
          ...own,
          for (final r in ui)
            if (greek || !_greek.hasMatch(String.fromCharCode(r))) r,
        };
      }(),
  };
}

void main() {
  test('the table of the fonts is what the font files can draw', () {
    final needed = _needed();
    final computed = <String, Set<String>>{};
    for (final MapEntry(key: id, value: font) in tileFonts.entries) {
      final file = switch (font.family) {
        monoFont => 'assets/fonts/JetBrainsMono',
        'TileAtkinson' => 'assets/tiles/fonts/AtkinsonHyperlegibleNext',
        final f =>
          'assets/tiles/fonts/${id == 'fira' ? 'FiraSans' : f.substring(4)}',
      };
      final have = _cmap('$file-Regular.ttf')
          .intersection(_cmap('$file-Bold.ttf'));
      final missing = {
        for (final e in needed.entries)
          if (!have.containsAll(e.value)) e.key,
      };
      if (missing.isNotEmpty) computed[id] = missing;
    }
    expect(fontMissing, computed);
  });

  test('the two cut fonts keep Cyrillic, and Fira Sans Greek', () {
    for (final style in ['Regular', 'Bold']) {
      final fira = _cmap('assets/tiles/fonts/FiraSans-$style.ttf');
      final nunito = _cmap('assets/tiles/fonts/Nunito-$style.ttf');
      expect(fira, containsAll('АЯаяЁёЇїΑΩαω'.runes));
      expect(nunito, containsAll('АЯаяЁёЇї'.runes));
    }
  });

  test('a font without the letters gives way, and the choice is kept', () {
    expect(fontFor('atkinson', 'en'), defaultTileFont);
    expect(fontFor('atkinson', 'es'), 'atkinson');
    expect(fontFor('nunito', 'ca'), 'nunito');
    expect(fontFor('gone', 'en'), defaultTileFont);
    // the default has no Cyrillic: Fira Sans stands in, for the words or for
    // the interface alone
    expect(fontFor(defaultTileFont, 'ru'), 'fira');
    expect(fontFor(defaultTileFont, 'uk'), 'fira');
    expect(fontFor(defaultTileFont, 'en', 'uk'), 'fira');
    expect(fontFor('bitter', 'ru', 'ru'), 'bitter');
  });

  testWidgets('the font setting leaves out a font without the letters', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'tileFont': 'atkinson'});
    tester.view
      ..physicalSize = const Size(360, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(appState.load);
    expect(appState.lang, 'en');
    expect(fontInUse, defaultTileFont);
    await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('font-swiper')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('not: русский, українська'), findsOneWidget);
    final seen = <String>{};
    for (var i = 0; i < tileFonts.length; i++) {
      await tester.tap(find.byKey(const ValueKey('font-next')));
      await tester.pumpAndSettle();
      seen.add(appState.tileFont);
    }
    expect(seen, tileFonts.keys.toSet()..remove('atkinson'));
    // in a language it has the letters of, the stored choice is drawn
    appState
      ..setTileFont('atkinson')
      ..lang = 'es';
    expect(fontInUse, 'atkinson');
  });
}
