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
}
