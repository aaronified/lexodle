import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/main.dart' show buildTheme;
import 'package:lexodle/tonal.dart';
import 'package:lexodle/ui_kit.dart';

Widget _app(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.dark),
  home: Scaffold(
    body: Center(child: SizedBox(width: 300, child: child)),
  ),
);

const _items = [
  (4, '4', 'hard'),
  (5, '5', ''),
  (6, '6', 'normal'),
  (8, '8', ''),
];

class _Host extends StatefulWidget {
  const _Host({required this.log});
  final List<int> log;
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  int sel = 5;
  @override
  Widget build(BuildContext context) => DotSlider<int>(
    title: 'tries',
    items: _items,
    selected: sel,
    onChanged: (v) {
      widget.log.add(v);
      setState(() => sel = v);
    },
  );
}

BoxDecoration _deco(WidgetTester t, String key) =>
    t.widget<DecoratedBox>(find.byKey(ValueKey(key))).decoration
        as BoxDecoration;

void main() {
  testWidgets('a dot per stop, the chosen part pink, a flat 14 px thumb', (
    t,
  ) async {
    await t.pumpWidget(_app(_Host(log: [])));
    final ctx = t.element(find.byType(DotSlider<int>));
    final c = Theme.of(ctx).colorScheme;
    final line = tonesOf(ctx).line;
    expect(t.getSize(find.byKey(const ValueKey('slider-tries'))).height, 28);
    expect(find.text('tries'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    expect(find.text('hard'), findsNothing);
    for (var k = 0; k < _items.length; k++) {
      final key = 'slider-tries-dot-$k';
      expect(t.getSize(find.byKey(ValueKey(key))), const Size(6, 6));
      expect(_deco(t, key).color, k <= 1 ? c.primary : line);
    }
    expect(
      t.getSize(find.byKey(const ValueKey('slider-tries-thumb'))),
      const Size(14, 14),
    );
    expect(_deco(t, 'slider-tries-thumb').color, c.primary);
    // the thumb sits on the chosen dot
    expect(
      t.getCenter(find.byKey(const ValueKey('slider-tries-thumb'))),
      t.getCenter(find.byKey(const ValueKey('slider-tries-dot-1'))),
    );
  });

  testWidgets('a tap picks the nearest stop, a drag runs to the end', (
    t,
  ) async {
    final log = <int>[];
    await t.pumpWidget(_app(_Host(log: log)));
    await t.tapAt(
      t.getCenter(find.byKey(const ValueKey('slider-tries-dot-2'))) +
          const Offset(8, 0),
    );
    await t.pump();
    expect(log.last, 6);
    expect(find.text('normal'), findsOneWidget);
    await t.drag(
      find.byKey(const ValueKey('slider-tries')),
      const Offset(400, 0),
    );
    await t.pump();
    expect(log.last, 8);
    await t.drag(
      find.byKey(const ValueKey('slider-tries')),
      const Offset(-400, 0),
    );
    await t.pump();
    expect(log.last, 4);
    expect(find.text('hard'), findsOneWidget);
  });

  testWidgets('greyed, it ignores drags and reports taps', (t) async {
    final got = <int>[];
    var taps = 0;
    await t.pumpWidget(
      _app(
        DotSlider<int>(
          title: 'hearts',
          items: const [(1, '1', ''), (2, '2', ''), (3, '3', '')],
          selected: 1,
          enabled: false,
          onChanged: got.add,
          onDisabledTap: () => taps++,
        ),
      ),
    );
    await t.drag(
      find.byKey(const ValueKey('slider-hearts')),
      const Offset(400, 0),
      warnIfMissed: false,
    );
    await t.pump();
    expect(got, isEmpty);
    await t.tap(find.text('hearts'), warnIfMissed: false);
    expect(taps, 1);
  });

  testWidgets('a callback that throws is logged, not raised', (t) async {
    await t.pumpWidget(
      _app(
        DotSlider<int>(
          title: 'length',
          items: const [(4, '4', ''), (5, '5', '')],
          selected: 4,
          onChanged: (_) => throw StateError('no'),
        ),
      ),
    );
    await t.tapAt(
      t.getCenter(find.byKey(const ValueKey('slider-length-dot-1'))),
    );
    await t.pump();
    expect(t.takeException(), isNull);
  });

  testWidgets('on a narrow line the title gives way, the value stays whole', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 220,
              child: DotSlider<int>(
                title: 'shared letters',
                items: const [(0, '0%', 'never'), (5, '5%', '')],
                selected: 0,
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    expect(t.takeException(), isNull);
    expect(find.text('0%'), findsOneWidget);
    expect(find.text('never'), findsOneWidget);
  });
}
