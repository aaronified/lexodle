import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/flick.dart';
import 'package:lexodle/flip_reveal.dart';
import 'package:lexodle/page_sheet.dart';
import 'package:lexodle/stepper_choice.dart';

const _viewport = ValueKey('step-viewport');

Future<List<int>> _stepper(WidgetTester tester) async {
  final log = <int>[];
  var at = 0;
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 300,
            child: StatefulBuilder(
              builder: (context, set) => StepperChoice<int>(
                items: [for (var i = 0; i < 10; i++) (i, 'item $i', null)],
                selected: at,
                onChanged: (v) => set(() {
                  at = v;
                  log.add(v);
                }),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  return log;
}

void main() {
  test('a normal flick is one item, a hard one two, three at most', () {
    expect(flickSteps(600, 9), 1);
    expect(flickSteps(-2500, 9), 1);
    expect(flickSteps(3500, 9), 2);
    expect(flickSteps(-20000, 9), 3);
    expect(flickSteps(20000, 1), 1);
    expect(flickSteps(double.nan, 9), 1);
  });

  testWidgets('a hard flick glides over several values and reports one', (
    tester,
  ) async {
    final log = await _stepper(tester);
    await tester.fling(find.byKey(_viewport), const Offset(-100, 0), 3000);
    await tester.pumpAndSettle();
    expect(log, hasLength(1));
    expect(log.single, inInclusiveRange(2, 3));
    expect(find.text('item ${log.single}'), findsOneWidget);
  });

  testWidgets('a touch catches the glide and settles there', (tester) async {
    final log = await _stepper(tester);
    await tester.fling(find.byKey(_viewport), const Offset(-100, 0), 8000);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(log, isEmpty);
    final touch = await tester.startGesture(
      tester.getCenter(find.byKey(_viewport)),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await touch.up();
    await tester.pumpAndSettle();
    expect(log, hasLength(1));
    expect(log.single, inInclusiveRange(1, 3));
    expect(find.text('item ${log.single}'), findsOneWidget);
  });

  group('the sheet handle', () {
    final handle = find.byKey(const ValueKey('sheet-handle'));
    double top(WidgetTester t) => t.getTopLeft(find.byType(PageSheet)).dy;

    Future<void> open(WidgetTester tester) async {
      // the sheet's own times, not the tests' instant ones
      Flips.instant = false;
      addTearDown(() => Flips.instant = true);
      await tester.binding.setSurfaceSize(const Size(420, 900));
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push(
                context,
                PageSheetRoute<void>(
                  builder: (_) => const PageSheet(title: 's', child: Text('i')),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('follows the finger one to one, and back', (tester) async {
      await open(tester);
      final start = top(tester);
      final g = await tester.startGesture(tester.getCenter(handle));
      // past the touch slop
      await g.moveBy(const Offset(0, 30));
      await tester.pump();
      final slop = top(tester);
      await g.moveBy(const Offset(0, 100));
      await tester.pump();
      expect(top(tester) - slop, closeTo(100, 1));
      await g.up();
      // and no jump on letting go
      await tester.pump();
      expect(top(tester), closeTo(slop + 100, 1));
      await tester.pumpAndSettle();
      expect(top(tester), closeTo(start, .1));
    });

    testWidgets('a flick up from far down opens it again', (tester) async {
      await open(tester);
      final start = top(tester);
      final g = await tester.startGesture(tester.getCenter(handle));
      var time = Duration.zero;
      Future<void> move(double dy) async {
        time += const Duration(milliseconds: 16);
        await g.moveBy(Offset(0, dy), timeStamp: time);
        await tester.pump(const Duration(milliseconds: 16));
      }

      await move(30);
      await move(500);
      for (var i = 0; i < 5; i++) {
        await move(-30);
      }
      await g.up(timeStamp: time);
      await tester.pumpAndSettle();
      expect(find.byType(PageSheet), findsOneWidget);
      expect(top(tester), closeTo(start, .1));
    });

    testWidgets('a flick down carries on until it is gone', (tester) async {
      await open(tester);
      final start = top(tester);
      await tester.fling(handle, const Offset(0, 150), 1500);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(top(tester), greaterThan(start + 150));
      await tester.pumpAndSettle();
      expect(find.byType(PageSheet), findsNothing);
    });
  });
}
