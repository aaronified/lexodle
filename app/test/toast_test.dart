import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/ui.dart';

/// Lets [ms] go by in steps of a frame or so (a toast needs a frame after each
/// of its stages to go on to the next).
Future<void> wait(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 50) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  test('a toast stays long enough to read, and never more than 3 s', () {
    expect(toastDuration(''), const Duration(milliseconds: 1500));
    expect(toastDuration('link copied'), const Duration(milliseconds: 1500));
    expect(
      toastDuration('hint bought · -50 lex'),
      const Duration(milliseconds: 1500),
    );
    // 40 ms for each letter past 25
    expect(toastDuration('a' * 35), const Duration(milliseconds: 1900));
    expect(toastDuration('a' * 500), const Duration(seconds: 3));
  });

  testWidgets('a toast shows, replaces the one before, and goes by itself', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                TextButton(
                  onPressed: () => showToast(context, 'first'),
                  child: const Text('one'),
                ),
                TextButton(
                  onPressed: () => showToast(context, 'link copied'),
                  child: const Text('two'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('one'));
    await wait(tester, 400);
    expect(find.text('first'), findsOneWidget);
    // a second toast takes the place of the first
    await tester.tap(find.text('two'));
    await wait(tester, 800);
    expect(find.text('first'), findsNothing);
    expect(find.text('link copied'), findsOneWidget);
    // it is still there a second on, and gone about 2.3 s after it was made
    // (0.25 s coming in, 1.5 s on show, and its exit)
    await wait(tester, 1000);
    expect(find.text('link copied'), findsOneWidget);
    await wait(tester, 1600);
    expect(find.text('link copied'), findsNothing);
  });

  /// A page with a button that shows a toast, and [anchor] (a keyboard's
  /// stand-in) at its foot when given.
  Future<void> page(WidgetTester tester, {double? anchor}) async {
    await tester.binding.setSurfaceSize(const Size(412, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                TextButton(
                  onPressed: () => showToast(context, 'letters locked'),
                  child: const Text('show'),
                ),
                const Spacer(),
                if (anchor != null)
                  ToastAnchor(
                    child: SizedBox(
                      key: const ValueKey('keys'),
                      height: anchor,
                    ),
                  ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('show'));
    await wait(tester, 400);
    expect(find.text('letters locked'), findsOneWidget);
  }

  testWidgets('a toast sits just above a keyboard, not over its keys', (
    tester,
  ) async {
    await page(tester, anchor: 300);
    final toast = tester.getRect(find.byKey(const ValueKey('toast')));
    final keys = tester.getRect(find.byKey(const ValueKey('keys')));
    expect(toast.bottom, moreOrLessEquals(keys.top - toastLiftGap));
    expect(toast.height, toastHeight);
  });

  testWidgets('with no keyboard a toast stays at the foot', (tester) async {
    await page(tester);
    final toast = tester.getRect(find.byKey(const ValueKey('toast')));
    expect(toast.bottom, moreOrLessEquals(860 - toastFootGap));
  });

  testWidgets('a toast is see-through, its text is not', (tester) async {
    await page(tester);
    expect(toastAlpha, .75);
    final box = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byKey(const ValueKey('toast')),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    final fill = (box.decoration as BoxDecoration).color!;
    expect(fill.a, moreOrLessEquals(toastAlpha));
    final text = tester.widget<RichText>(
      find
          .descendant(
            of: find.byKey(const ValueKey('toast')),
            matching: find.byType(RichText),
          )
          .first,
    );
    expect(text.text.style?.color?.a ?? 1, 1);
  });

  testWidgets('the close button dismisses a toast', (tester) async {
    await page(tester);
    expect(find.bySemanticsLabel('close'), findsOneWidget);
    final area = tester.getSize(find.byKey(const ValueKey('toast-close')));
    expect(area.width, 48);
    expect(area.height, greaterThanOrEqualTo(48));
    await tester.tap(find.byKey(const ValueKey('toast-close')));
    await wait(tester, 600);
    expect(find.text('letters locked'), findsNothing);
  });

  for (final (name, drag) in [
    ('up', const Offset(0, -80)),
    ('down', const Offset(0, 80)),
    ('left', const Offset(-80, 0)),
    ('right', const Offset(80, 0)),
  ]) {
    testWidgets('a drag $name of more than 60 dismisses a toast', (
      tester,
    ) async {
      await page(tester, anchor: 300);
      await tester.drag(
        find.text('letters locked'),
        drag,
        touchSlopY: 0,
        touchSlopX: 0,
      );
      await wait(tester, 600);
      expect(find.text('letters locked'), findsNothing);
    });
  }

  testWidgets('a short drag lets a toast spring back', (tester) async {
    await page(tester, anchor: 300);
    final before = tester.getRect(find.byKey(const ValueKey('toast')));
    await tester.drag(
      find.text('letters locked'),
      const Offset(0, -40),
      touchSlopY: 0,
    );
    await wait(tester, 300);
    expect(find.text('letters locked'), findsOneWidget);
    expect(
      tester.getRect(find.byKey(const ValueKey('toast'))).top,
      moreOrLessEquals(before.top),
    );
  });
}
