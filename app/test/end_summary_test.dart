import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/end_summary.dart';
import 'package:lexodle/l10n/gen/app_localizations.dart';
import 'package:lexodle/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  String praise(int used, int? tries) =>
      praiseLine(won: true, used: used, tries: tries);

  test('six tries: each try has its own line', () {
    expect(
      [for (var n = 1; n <= 6; n++) praise(n, 6)],
      [
        'first try. remarkable.',
        'two tries. brilliant.',
        'three tries. lovely work.',
        'four tries. well played.',
        'five tries. nicely done.',
        'the last try, and you got there.',
      ],
    );
  });

  test('other limits go by the share used, and name no count', () {
    expect(praise(2, 10), 'brilliant.');
    expect(praise(5, 9), 'well played.');
    expect(praise(9, 10), 'nicely done.');
    expect(praise(10, 10), 'the last try, and you got there.');
    // no limit: there is no last try
    expect(praise(3, null), 'three tries. lovely work.');
    expect(praise(12, null), 'nicely done.');
  });

  test('only a daily that was lost today promises tomorrow', () {
    String lost({bool promise = false, bool words = false}) => praiseLine(
      won: false,
      used: 6,
      tries: 6,
      promise: promise,
      words: words,
    );
    expect(lost(), 'this one got away.');
    expect(lost(promise: true), 'this one got away. a new word tomorrow.');
    expect(
      lost(promise: true, words: true),
      'this one got away. new words tomorrow.',
    );
  });

  test('the first rule that fits wins, on the numbers as shown', () {
    String line(double s, [double? l, double? r]) =>
        plainLine(skill: s, luck: l, risk: r);
    expect(line(89.5, 50, 90), 'every guess pulled its weight');
    expect(line(50, 20, 90), 'luck was on your side');
    expect(line(50, -20, 90), 'the replies were stingy this time');
    expect(line(50, 0, 40), 'you took some bold chances');
    expect(line(70, 0, 0), 'your guesses narrowed it down well');
    expect(line(69), 'there was a sharper guess or two to be had');
  });

  testWidgets('the line opens to the numbers, and stays open', (tester) async {
    await appState.load();
    Widget page(Key key) => MaterialApp(
      home: Scaffold(
        body: EndNumbers(
          key: key,
          line: 'a line',
          numbers: const Text('numbers here'),
        ),
      ),
    );
    await tester.pumpWidget(page(const Key('a')));
    expect(find.text('numbers here'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('end-numbers')));
    await tester.pump();
    expect(find.text('numbers here'), findsOneWidget);
    expect(find.text('hide'), findsOneWidget);
    // another panel opens the same way
    await tester.pumpWidget(page(const Key('b')));
    expect(find.text('numbers here'), findsOneWidget);
    await appState.load();
    expect(appState.endNumbersOpen, isTrue);
  });

  testWidgets('huge German text fits a small screen', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await appState.load();
    appState.endNumbersOpen = false;
    final de = lookupAppLocalizations(const Locale('de'));
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(3)),
          child: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  PraiseLine(de.endPraiseLostWords),
                  EndNumbers(line: de.endLineLooser, numbers: const SizedBox()),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
