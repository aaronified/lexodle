import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/game_header.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/ui.dart' show FlagBadge;
import 'package:lexodle/words.dart';

void main() {
  const english = Language('en', 'English', 'English', [5], {}, 'svg:gb');

  Future<void> title(WidgetTester tester, GameMode mode) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => gameTitle(
            context,
            language: english,
            mode: mode,
            text: '5 letters · 6 tries',
          ),
        ),
      ),
    ),
  );

  testWidgets('a game title shows the flag of its language', (tester) async {
    await title(tester, GameMode.classic);
    expect(find.byType(FlagBadge), findsOneWidget);
    expect(find.text('5 letters · 6 tries'), findsOneWidget);
  });

  testWidgets('an equations title has no flag, and keeps the rest', (
    tester,
  ) async {
    await title(tester, GameMode.equations);
    expect(find.byType(FlagBadge), findsNothing);
    expect(find.text('5 letters · 6 tries'), findsOneWidget);
  });
}
