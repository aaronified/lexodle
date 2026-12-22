// No text of the app is smaller than 13 at the default text size: a literal
// font size below it in lib fails here, and so does a Material text style the
// theme leaves smaller. A size worked out from a tile or a dot is on a list.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/ui.dart';

/// The font sizes that are a share of a box, and are under the floor on a small
/// one: the file, and the expression as written.
const scaled = {
  // the letter of a tile (tiny in a preview, or a review on a narrow phone)
  ('lib/ui.dart', 'squished == true ? captionSize : size * .5'),
  // the counts beside the row of a blind game, as high as its tiles
  ('lib/blind_solver.dart', 'size * .5'),
  ('lib/first_run/lesson_boards.dart', 'tile * .5'),
  ('lib/game.dart', 'tile * .5'),
  ('lib/review.dart', 'tile * .5'),
  // the i in the dot of a tile
  ('lib/master_page.dart', 'dot * .7'),
  // the bulb of a hint is an icon, drawn as the glyph of its font
  ('lib/ui.dart', 'size'),
};

/// Every `fontSize:` of [source], with a default value (`fontSize = 13`) and a
/// `...Size = 13.0` constant, as (line number, expression).
Iterable<(int, String)> sizesIn(String source) sync* {
  final start = RegExp(r'\bfontSize\s*[:=]\s*|\b\w+(?:Sub|Label)?Size = ');
  for (final m in start.allMatches(source)) {
    // up to the comma, bracket or semicolon that ends the expression
    var depth = 0, i = m.end;
    for (; i < source.length; i++) {
      final ch = source[i];
      if ('([{'.contains(ch)) depth++;
      if (')]}'.contains(ch) && --depth < 0) break;
      if (depth == 0 && (ch == ',' || ch == ';')) break;
    }
    final line = '\n'.allMatches(source.substring(0, m.start)).length + 1;
    final isFont = m[0]!.startsWith('fontSize');
    final name = m[0]!.split(' ').first;
    if (!isFont && !const {'captionSize', 'chooserSubSize'}.contains(name)) {
      continue;
    }
    yield (line, source.substring(m.end, i).replaceAll(RegExp(r'\s+'), ' '));
  }
}

/// Whether [expression] can give a size under the floor: a number of its own
/// below 13, or a product (a share of something else).
bool under(String expression) {
  // an index or an argument in brackets, and a comparison, are not sizes
  final e = expression.replaceAll(RegExp(r'[=<>]=?\s*[\d.]+'), '');
  if (e.contains('*')) return true;
  return RegExp(r'(?<![\w.])\d*\.?\d+')
      .allMatches(e)
      .any((m) => double.parse(m[0]!) < captionSize && m[0] != '.75');
}

void main() {
  test('the check sees a small size however it is written', () {
    String one(String s) => sizesIn(s).single.$2;
    expect(under(one('TextStyle(fontSize: 12, height: 1.5)')), isTrue);
    expect(under(one('TextStyle(fontSize: 11.5)')), isTrue);
    expect(under(one('TextStyle(\n fontSize: big\n ? 14\n : 12)')), isTrue);
    expect(under(one('fontSize: (i) => const [12.0, 14.0][i],')), isTrue);
    expect(under(one('{double fontSize = 10,}')), isTrue);
    expect(under(one('const chooserSubSize = 11.0;')), isTrue);
    expect(under(one('fontSize: tile * .5,')), isTrue);
    expect(under(one('TextStyle(fontSize: 13)')), isFalse);
    expect(under(one('fontSize: a.length > 1 ? 13 : 21,')), isFalse);
    expect(under(one('fontSize: captionSize,')), isFalse);
  });

  test('no font size in lib is under 13', () {
    expect(captionSize, 13);
    final small = <String>[];
    final used = <(String, String)>{};
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final path = f.path.replaceAll(r'\', '/');
      for (final (line, size) in sizesIn(f.readAsStringSync())) {
        if (scaled.contains((path, size))) {
          used.add((path, size));
        } else if (under(size)) {
          small.add('$path:$line  fontSize: $size');
        }
      }
    }
    expect(small, isEmpty, reason: 'use captionSize (13) or more');
    expect(scaled.difference(used), isEmpty, reason: 'gone from lib');
  });

  testWidgets('no text style of the theme is under 13', (tester) async {
    late TextTheme t;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Builder(
          builder: (context) {
            t = Theme.of(context).textTheme;
            return const SizedBox();
          },
        ),
      ),
    );
    for (final s in [
      t.bodySmall,
      t.bodyMedium,
      t.bodyLarge,
      t.labelSmall,
      t.labelMedium,
      t.labelLarge,
      t.titleSmall,
    ]) {
      expect(s!.fontSize, greaterThanOrEqualTo(captionSize));
    }
  });
}
