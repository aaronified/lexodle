import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/stepper_choice.dart';
import 'package:lexodle/main.dart' show buildTheme;

/// The narrow chevrons of a short stepper are 48 to touch (#341).
void main() {
  for (final narrow in [false, true]) {
    testWidgets('chevrons take 48 by 48, narrow $narrow', (t) async {
      final picked = <int>[];
      await t.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 160,
                child: StepperChoice<int>(
                  inside: true,
                  narrow: narrow,
                  items: const [(1, 'one', null), (2, 'two', null)],
                  selected: 1,
                  onChanged: picked.add,
                ),
              ),
            ),
          ),
        ),
      );
      final box = t.getRect(find.byType(StepperChoice<int>));
      for (final icon in [Icons.chevron_left, Icons.chevron_right]) {
        final button = find.widgetWithIcon(IconButton, icon);
        expect(t.getSize(button), const Size(48, 48));
        // drawn where it was: centred in its 26 or 38 of the row
        final w = narrow ? 26.0 : 38.0;
        expect(
          t.getCenter(find.byIcon(icon)).dx,
          icon == Icons.chevron_left ? box.left + w / 2 : box.right - w / 2,
        );
      }
      // a tap at the inner edge of the area steps
      await t.tapAt(Offset(box.left + 45, box.center.dy));
      await t.pumpAndSettle();
      expect(picked, [2]);
    });
  }
}
