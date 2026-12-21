import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/split_plot.dart';

void main() {
  Widget host(int? highlight) => MaterialApp(
    theme: buildTheme(Brightness.dark),
    home: Scaffold(
      body: Center(
        // a phone's solver column: 360 dp less its gutters
        child: SizedBox(
          width: 322,
          child: SplitPlot(
            word: 'slats',
            groups: const [(0, 36), (1, 16), (2, 16)],
            average: 13.8,
            length: 5,
            highlight: highlight,
          ),
        ),
      ),
    ),
  );

  testWidgets('the help line under the plot is whole on a phone (#332)', (
    tester,
  ) async {
    await tester.pumpWidget(host(null));
    await tester.pump(const Duration(seconds: 1));
    final box = tester.getSize(find.byKey(const ValueKey('split-line')));
    final text = tester.getSize(
      find.text('use it, then tap its tiles to see where the game puts you'),
    );
    expect(text.height, lessThanOrEqualTo(box.height));
    expect(box.height, greaterThanOrEqualTo(32));
  });

  testWidgets('a lit colouring keeps the two lines of room', (tester) async {
    // the idle line wraps to two lines on a phone (in the app's font), so the
    // one-line words of a colouring keep that room and the plot stays put
    await tester.pumpWidget(host(1));
    await tester.pump(const Duration(seconds: 1));
    final lit = tester.getSize(find.byKey(const ValueKey('split-line')));
    expect(lit.height, greaterThanOrEqualTo(32));
  });
}
