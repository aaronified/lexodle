import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/changelog.dart';

void main() {
  test('one summary per line, blanks dropped', () {
    expect(parseChangelog('a\n\n  b  \n'), ['a', 'b']);
    expect(parseChangelog(''), isEmpty);
  });

  test('the web build writes the list before it builds', () {
    final yml = File('../.github/workflows/pages.yml').readAsStringSync();
    final write = yml.indexOf('> app/assets/changelog.txt');
    expect(write, isNot(-1));
    expect(write, lessThan(yml.indexOf('flutter build web')));
  });

  testWidgets('the dialog lists the summaries and closes', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showChangelog(context, const ['one', 'two']),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('· one'), findsOneWidget);
    expect(find.text('· two'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('sheet-close')));
    await tester.pumpAndSettle();
    expect(find.text('· one'), findsNothing);
  });
}
