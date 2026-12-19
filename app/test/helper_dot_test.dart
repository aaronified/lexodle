import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/logic.dart' show Mark;
import 'package:lexodle/main.dart' show buildTheme;
import 'package:lexodle/ui.dart';

/// The colour of the circle drawn under [key].
Color _dot(WidgetTester t, String key) {
  final box = t.widget<Container>(find.byKey(ValueKey(key)));
  return (box.decoration! as BoxDecoration).color!;
}

void main() {
  for (final b in Brightness.values) {
    final theme = buildTheme(b);
    final ink = b == Brightness.light ? 'black' : 'white';

    testWidgets('the settled dot is $ink in the ${b.name} theme, on any tile', (
      t,
    ) async {
      for (final m in Mark.values) {
        await t.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Center(child: MarkTile('e', mark: m, size: 56, helper: true)),
          ),
        );
        expect(_dot(t, 'helper-dot'), theme.colorScheme.onSurface);
        expect(helperDotColor(theme.colorScheme), theme.colorScheme.onSurface);
      }
      final on = theme.colorScheme.onSurface;
      expect(
        b == Brightness.light
            ? on.computeLuminance() < .05
            : on.computeLuminance() > .7,
        isTrue,
        reason: '$ink: ${on.computeLuminance()}',
      );
    });

    testWidgets('the plain-tile dots keep their colours (${b.name})', (
      t,
    ) async {
      for (final m in Mark.values) {
        await t.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Center(child: MarkTile('e', size: 56, seen: m)),
          ),
        );
        expect(_dot(t, 'seen-dot'), markColors(theme.colorScheme, m).$1);
      }
    });
  }
}
