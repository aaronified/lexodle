import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/stepper_choice.dart';

const _items = <(int, String, String?)>[
  (1, 'off', 'nothing until the end'),
  (2, 'skill only', 'skill after each guess'),
  (3, 'skill + luck', 'skill and luck'),
  (4, 'full help', 'everything'),
];

/// A slider that keeps its own selection, like the home screen's does.
class _Host extends StatefulWidget {
  const _Host({required this.log, this.start = 2});
  final List<int> log;
  final int start;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late int value = widget.start;

  @override
  Widget build(BuildContext context) => MaterialApp(
    theme: buildTheme(Brightness.dark),
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 360,
          child: StepperChoice<int>(
            items: _items,
            selected: value,
            onChanged: (v) {
              widget.log.add(v);
              setState(() => value = v);
            },
          ),
        ),
      ),
    ),
  );
}

final _viewport = find.byKey(const ValueKey('step-viewport'));
IconButton _chevron(WidgetTester t, String tip) => t.widget<IconButton>(
  find.widgetWithIcon(
    IconButton,
    tip == 'next' ? Icons.chevron_right : Icons.chevron_left,
  ),
);

double _opacity(WidgetTester t, String key) =>
    t.widget<Opacity>(find.byKey(ValueKey(key))).opacity;

void main() {
  testWidgets('shows the label and its subtitle, and a dot per position', (
    tester,
  ) async {
    await tester.pumpWidget(_Host(log: []));
    expect(find.text('skill only'), findsOneWidget);
    expect(find.text('skill after each guess'), findsOneWidget);
    expect(find.text('off'), findsNothing); // one at a time
  });

  testWidgets('the chevrons step, and loop round at the ends', (tester) async {
    final log = <int>[];
    await tester.pumpWidget(_Host(log: log, start: 1));
    // a loop: both chevrons always work, from the first or the last value
    expect(_chevron(tester, 'prev').onPressed, isNotNull);
    expect(_chevron(tester, 'next').onPressed, isNotNull);
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
    expect(find.text('skill only'), findsOneWidget);
    expect(log, [2]);
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
    expect(find.text('full help'), findsOneWidget);
    // next from the last is the first
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
    expect(find.text('off'), findsOneWidget);
    // and previous from the first is the last
    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    expect(find.text('full help'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    expect(find.text('skill + luck'), findsOneWidget);
  });

  testWidgets(
    'a drag moves the value with the pointer: out fades, next fades in',
    (tester) async {
      final log = <int>[];
      await tester.pumpWidget(_Host(log: log));
      final g = await tester.startGesture(tester.getCenter(_viewport));
      // the first movement only gets past the touch slop; the next ones drag
      await g.moveBy(const Offset(-40, 0));
      await g.moveBy(const Offset(-40, 0));
      await tester.pump();

      // part-way: the current value has slid left and faded, its neighbour is
      // arriving from the right and fading up
      final current = _opacity(tester, 'step-current');
      final incoming = _opacity(tester, 'step-incoming');
      expect(current, inExclusiveRange(0.0, 1.0));
      expect(incoming, inExclusiveRange(0.0, 1.0));
      expect(current + incoming, closeTo(1, .001));
      expect(
        find.text('skill + luck'),
        findsOneWidget,
      ); // the next one is on its way in
      final cx = tester.getCenter(find.text('skill only')).dx;
      final nx = tester.getCenter(find.text('skill + luck')).dx;
      expect(cx, lessThan(tester.getCenter(_viewport).dx));
      expect(nx, greaterThan(cx));

      await g.moveBy(const Offset(-80, 0));
      await g.up();
      await tester.pumpAndSettle();
      expect(log, [3]); // dragged past the threshold: stepped to the next
      expect(find.text('skill + luck'), findsOneWidget);
    },
  );

  testWidgets('a short drag settles back and changes nothing', (tester) async {
    final log = <int>[];
    await tester.pumpWidget(_Host(log: log));
    final g = await tester.startGesture(tester.getCenter(_viewport));
    await g.moveBy(const Offset(30, 0));
    await g.up();
    await tester.pumpAndSettle();
    expect(log, isEmpty);
    expect(find.text('skill only'), findsOneWidget);
    expect(_opacity(tester, 'step-current'), 1);
  });

  testWidgets('a quick swipe steps either way', (tester) async {
    final log = <int>[];
    await tester.pumpWidget(_Host(log: log));
    await tester.fling(
      _viewport,
      const Offset(-60, 0),
      1500,
    ); // swipe left: next
    await tester.pumpAndSettle();
    expect(log, [3]);
    await tester.fling(
      _viewport,
      const Offset(60, 0),
      1500,
    ); // swipe right: previous
    await tester.pumpAndSettle();
    expect(log, [3, 2]);
  });

  testWidgets('dragging past an end brings in the other end and steps there', (
    tester,
  ) async {
    final log = <int>[];
    await tester.pumpWidget(_Host(log: log, start: 4)); // the last one
    final g = await tester.startGesture(tester.getCenter(_viewport));
    // the first movement only gets past the touch slop
    await g.moveBy(const Offset(-40, 0));
    await g.moveBy(const Offset(-80, 0));
    await tester.pump();
    // the first value comes in beside the last, following the finger
    expect(find.byKey(const ValueKey('step-incoming')), findsOneWidget);
    expect(find.text('off'), findsOneWidget);
    await g.moveBy(const Offset(-120, 0));
    await g.up();
    await tester.pumpAndSettle();
    expect(log, [1]);
    expect(find.text('off'), findsOneWidget);
  });

  testWidgets('sideways scrolling steps; plain vertical scrolling does not', (
    tester,
  ) async {
    final log = <int>[];
    await tester.pumpWidget(_Host(log: log));
    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(mouse.hover(tester.getCenter(_viewport)));

    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 120)));
    await tester.pumpAndSettle();
    expect(log, isEmpty, reason: 'vertical wheel is left for the page');

    await tester.sendEventToBinding(mouse.scroll(const Offset(80, 0)));
    await tester.pumpAndSettle();
    expect(log, [3]);

    await tester.pump(const Duration(milliseconds: 300));
    await tester.sendEventToBinding(mouse.scroll(const Offset(-80, 0)));
    await tester.pumpAndSettle();
    expect(log, [3, 2]);

    await tester.pump(const Duration(milliseconds: 300));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 80)));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(log, [3, 2, 3], reason: 'shift + wheel scrolls sideways');
  });

  testWidgets('after a click the arrow keys step', (tester) async {
    final log = <int>[];
    await tester.pumpWidget(_Host(log: log));
    await tester.tap(_viewport);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(log, [3, 2]);
  });

  Widget popupHost(
    List<int> log, {
    int start = 2,
    List<(int, String, String?)> items = _items,
  }) => MaterialApp(
    theme: buildTheme(Brightness.dark),
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 360,
          child: StatefulBuilder(
            builder: (context, set) => StepperChoice<int>(
              compact: true,
              caption: 'helper',
              popupTitle: 'helper',
              leading: (v) => Text('#$v', key: ValueKey('lead-$v')),
              items: items,
              selected: start,
              onChanged: (v) {
                log.add(v);
                set(() => start = v);
              },
            ),
          ),
        ),
      ),
    ),
  );

  testWidgets('with a popup title a tap opens the choices', (tester) async {
    final log = <int>[];
    await tester.pumpWidget(popupHost(log));
    expect(find.byKey(const ValueKey('lead-2')), findsOneWidget);
    await tester.tap(_viewport);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pick-sheet')), findsOneWidget);
    expect(find.text('helper'), findsWidgets);
    // every choice is a row, its lead beside it
    for (final (v, label, _) in _items) {
      expect(find.byKey(ValueKey('pick-$v')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(ValueKey('pick-$v')),
          matching: find.text(label),
        ),
        findsOneWidget,
      );
    }
    await tester.tap(find.byKey(const ValueKey('pick-4')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pick-sheet')), findsNothing);
    expect(log, [4]);
    expect(find.text('full help'), findsOneWidget);
  });

  testWidgets('the popup closed without a choice changes nothing', (
    tester,
  ) async {
    final log = <int>[];
    await tester.pumpWidget(popupHost(log));
    await tester.tap(_viewport);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pick-close')));
    await tester.pumpAndSettle();
    expect(log, isEmpty);
    expect(find.text('skill only'), findsOneWidget);
  });

  testWidgets('without a popup title or onTap a tap opens nothing', (
    tester,
  ) async {
    final log = <int>[];
    await tester.pumpWidget(_Host(log: log));
    await tester.tap(_viewport);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pick-sheet')), findsNothing);
    expect(log, isEmpty);
  });

  testWidgets('onTap is called in place of the popup', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: SizedBox(
            width: 360,
            child: StepperChoice<int>(
              items: _items,
              selected: 1,
              popupTitle: 'helper',
              onTap: () => taps++,
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.tap(_viewport);
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(find.byKey(const ValueKey('pick-sheet')), findsNothing);
  });

  testWidgets('fewer choices than the index on show do not break it', (
    tester,
  ) async {
    Widget host(List<(int, String, String?)> items, int selected) =>
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: Scaffold(
            body: SizedBox(
              width: 360,
              child: StepperChoice<int>(
                items: items,
                selected: selected,
                onChanged: (_) {},
              ),
            ),
          ),
        );
    await tester.pumpWidget(host(_items, 4));
    expect(find.text('full help'), findsOneWidget);
    await tester.pumpWidget(host(_items.sublist(0, 2), 1));
    expect(tester.takeException(), isNull);
    expect(find.text('off'), findsOneWidget);
  });
}
