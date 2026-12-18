import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/hearts.dart';
import 'package:lexodle/ui.dart' show heartColor;

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('a lost heart is a cracked outline in the heart red at 75% '
        '(${brightness.name})', (tester) async {
      final theme = ThemeData(brightness: brightness);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Scaffold(
            body: Center(child: HeartsRow(total: 3, left: 1)),
          ),
        ),
      );
      expect(lostHeartAlpha, .75);
      expect(lostHeartStroke, 1.6);
      final red = heartColor(theme.colorScheme);
      // the outline and the crack, in the full red, faded together
      expect(
        find.byKey(const ValueKey('heart-1-lost')),
        paints
          ..path(style: PaintingStyle.stroke, color: red)
          ..path(style: PaintingStyle.stroke, color: red),
      );
      // a whole heart is still filled
      expect(
        find.byKey(const ValueKey('heart-0-throbbing')),
        paints..path(style: PaintingStyle.fill, color: red),
      );
    });
  }
}
