import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/diy_controls.dart';
import 'package:lexodle/main.dart' show buildTheme;
import 'package:lexodle/stepper_choice.dart' show StepperDots;
import 'package:lexodle/tonal.dart';
import 'package:lexodle/ui.dart' show disabledArrowColor, radiusContainer;

const _items = <(String, String)>[
  ('a', 'alpha'),
  ('b', 'beta'),
  ('c', 'gamma'),
  ('d', 'delta'),
];

Widget _app(Widget child) => MaterialApp(
  theme: ThemeData(colorScheme: const ColorScheme.dark()),
  home: Scaffold(
    body: Center(child: SizedBox(width: 300, child: child)),
  ),
);

class _Swipe extends StatefulWidget {
  const _Swipe({required this.start, this.refuse = false, required this.log});
  final String start;
  final bool refuse;
  final List<String> log;
  @override
  State<_Swipe> createState() => _SwipeState();
}

class _SwipeState extends State<_Swipe> {
  late String sel = widget.start;
  @override
  Widget build(BuildContext context) => SwipeChoice<String>(
    title: 'rules',
    items: _items,
    selected: sel,
    onChanged: (v) {
      widget.log.add(v);
      if (!widget.refuse) setState(() => sel = v);
    },
  );
}

double _dx(WidgetTester t, String label) => t.getCenter(find.text(label)).dx;

void main() {
  testWidgets('chevrons step and dim at the ends', (t) async {
    final log = <String>[];
    await t.pumpWidget(_app(_Swipe(start: 'a', log: log)));
    // at the first choice the previous chevron does nothing
    await t.tap(find.byKey(const ValueKey('swipe-rules-prev')));
    await t.pumpAndSettle();
    expect(log, isEmpty);
    await t.tap(find.byKey(const ValueKey('swipe-rules-next')));
    await t.pumpAndSettle();
    expect(log, ['b']);
    await t.tap(find.byKey(const ValueKey('swipe-rules-next')));
    await t.tap(find.byKey(const ValueKey('swipe-rules-next')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('swipe-rules-next')));
    await t.pumpAndSettle();
    expect(log, ['b', 'c', 'd']);
    final next = t.widget<Text>(
      find.descendant(
        of: find.byKey(const ValueKey('swipe-rules-next')),
        matching: find.byType(Text),
      ),
    );
    // at an end the chevron takes the disabled arrow colour (3:1, #307)
    final ctx = t.element(find.byKey(const ValueKey('swipe-rules-next')));
    expect(next.style!.color, disabledArrowColor(Theme.of(ctx).colorScheme));
  });

  testWidgets('a drag changes the selection and stops at the ends', (t) async {
    final log = <String>[];
    await t.pumpWidget(_app(_Swipe(start: 'a', log: log)));
    final box = find.byKey(const ValueKey('swipe-rules'));
    // one slot is 300 - 88 = 212; dragging left by two slots goes two on
    await t.drag(box, const Offset(-424, 0));
    await t.pumpAndSettle();
    expect(log.last, 'c');
    // dragging far further stops at the last, no loop
    await t.drag(box, const Offset(-1500, 0));
    await t.pumpAndSettle();
    expect(log.last, 'd');
    await t.drag(box, const Offset(1500, 0));
    await t.pumpAndSettle();
    expect(log.last, 'a');
  });

  testWidgets('a refusal slides back', (t) async {
    final log = <String>[];
    await t.pumpWidget(_app(_Swipe(start: 'a', refuse: true, log: log)));
    final centre = t.getCenter(find.byKey(const ValueKey('swipe-rules'))).dx;
    await t.drag(
      find.byKey(const ValueKey('swipe-rules')),
      const Offset(-212, 0),
    );
    await t.pumpAndSettle();
    expect(log, ['b']);
    expect((_dx(t, 'alpha') - centre).abs(), lessThan(1));
  });

  testWidgets('line slider shows label and hint and reports the item', (
    t,
  ) async {
    final got = <int>[];
    await t.pumpWidget(
      _app(
        LineSlider<int>(
          title: 'tries',
          items: const [(4, '4', 'hard'), (5, '5', ''), (6, '6', 'normal')],
          selected: 5,
          onChanged: got.add,
        ),
      ),
    );
    expect(find.text('tries'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    expect(find.text('hard'), findsNothing);
    await t.drag(
      find.byKey(const ValueKey('slider-tries')),
      const Offset(400, 0),
    );
    await t.pumpAndSettle();
    expect(got.last, 6);
  });

  testWidgets('line slider shows the hint', (t) async {
    await t.pumpWidget(
      _app(
        LineSlider<int>(
          title: 'tries',
          items: const [(4, '4', 'hard'), (5, '5', '')],
          selected: 4,
          onChanged: (_) {},
        ),
      ),
    );
    expect(find.text('hard'), findsOneWidget);
  });

  testWidgets('a disabled line slider ignores drags and reports taps', (
    t,
  ) async {
    final got = <int>[];
    var taps = 0;
    await t.pumpWidget(
      _app(
        LineSlider<int>(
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
    );
    await t.pumpAndSettle();
    expect(got, isEmpty);
    await t.tap(find.text('hearts'));
    expect(taps, 1);
  });

  testWidgets('dropdown box taps', (t) async {
    var taps = 0;
    await t.pumpWidget(
      _app(
        DropdownBox(
          title: 'language',
          child: const Text('en'),
          onTap: () => taps++,
        ),
      ),
    );
    expect(find.text('language'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('dropdown-language')));
    expect(taps, 1);
  });

  testWidgets("filled: the stepper's box, chevrons and dots (#334)", (t) async {
    String sel = 'b';
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 170,
              child: StatefulBuilder(
                builder: (context, set) => SwipeChoice<String>(
                  title: 'rules',
                  items: _items,
                  selected: sel,
                  filled: true,
                  onChanged: (v) => set(() => sel = v),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final ctx = t.element(find.byType(SwipeChoice<String>));
    final box = t.widget<Container>(
      find
          .descendant(
            of: find.byKey(const ValueKey('swipe-rules')),
            matching: find.byType(Container),
          )
          .first,
    );
    final deco = box.decoration! as BoxDecoration;
    expect(deco.color, tonesOf(ctx).s1);
    expect(deco.border, isNull);
    expect(deco.borderRadius, BorderRadius.circular(radiusContainer));
    expect(t.getSize(find.byKey(const ValueKey('swipe-rules'))).height, 58);
    expect(find.byIcon(Icons.chevron_left), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right), findsOneWidget);
    final dots = find.byKey(const ValueKey('swipe-rules-dots'));
    expect(t.widget<StepperDots>(dots).count, 4);
    expect(t.widget<StepperDots>(dots).index, 1);
    expect(t.widget<StepperDots>(dots).small, isTrue);
    // the dots sit under the value, inside the box
    final value = t.getRect(find.text('beta'));
    final dotsRect = t.getRect(dots);
    expect(dotsRect.top, greaterThan(value.bottom));
    expect(
      dotsRect.bottom,
      lessThan(t.getRect(find.byKey(const ValueKey('swipe-rules'))).bottom),
    );
    await t.tap(find.byKey(const ValueKey('swipe-rules-next')));
    await t.pumpAndSettle();
    expect(sel, 'c');
    expect(t.widget<StepperDots>(dots).index, 2);
    // at the end the chevron takes the disabled arrow colour (3:1, #307)
    await t.tap(find.byKey(const ValueKey('swipe-rules-next')));
    await t.pumpAndSettle();
    final next = t.widget<Icon>(find.byIcon(Icons.chevron_right));
    expect(next.color, disabledArrowColor(Theme.of(ctx).colorScheme));
  });

  testWidgets("filled dropdown box: the stepper's box", (t) async {
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: DropdownBox(
            title: 'language',
            filled: true,
            child: const Text('en'),
            onTap: () {},
          ),
        ),
      ),
    );
    final ctx = t.element(find.byType(DropdownBox));
    final deco =
        t
                .widget<Container>(
                  find
                      .descendant(
                        of: find.byKey(const ValueKey('dropdown-language')),
                        matching: find.byType(Container),
                      )
                      .first,
                )
                .decoration!
            as BoxDecoration;
    expect(deco.color, tonesOf(ctx).s1);
    expect(deco.border, isNull);
    final caption = t.widget<Text>(find.text('language'));
    expect(caption.style!.color, Theme.of(ctx).colorScheme.onSurfaceVariant);
  });
}
