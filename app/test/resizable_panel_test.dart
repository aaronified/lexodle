import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/resizable_panel.dart';

void main() {
  testWidgets('a flick glides on, and a touch catches it', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ResizablePanel(
            header: const Text('head'),
            child: Column(
              children: [
                for (var i = 0; i < 100; i++)
                  SizedBox(height: 40, child: Text('row $i')),
              ],
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final scroll = t
        .widget<SingleChildScrollView>(find.byType(SingleChildScrollView))
        .controller!;
    await t.fling(
      find.byType(SingleChildScrollView),
      const Offset(0, -300),
      2000,
    );
    final atLift = scroll.offset;
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(scroll.offset, greaterThan(atLift));
    final touch = await t.startGesture(
      t.getCenter(find.byType(SingleChildScrollView)),
    );
    final caught = scroll.offset;
    await t.pump(const Duration(milliseconds: 500));
    expect(scroll.offset, caught);
    await touch.up();
  });
}
