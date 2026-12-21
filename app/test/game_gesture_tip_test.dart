import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/gesture_tips.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late WordBank bank;

  Future<void> open(WidgetTester tester, {Map<String, Object>? kept}) async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true, ...?kept});
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    await appState.load();
    appState.setup(lang: 'fr', length: 4, tries: 6, mode: GameMode.classic);
    bank = (await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'fr'),
      ),
    ))!;
    await tester.pumpWidget(
      MaterialApp(
        home: GamePage(bank: bank, random: Random(7)),
        onGenerateRoute: onGenerateRoute,
      ),
    );
    await tester.pump();
  }

  final lockTile = tipText(Gesture.lockTile);

  testWidgets('a new player sees one tip, under the tries left', (
    tester,
  ) async {
    await open(tester);
    expect(find.byKey(const ValueKey('gesture-tip')), findsOneWidget);
    expect(find.text(lockTile), findsOneWidget);
    expect(find.text('got it'), findsOneWidget);
    // under the tries left (the test font is wide: the tip takes two lines)
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('gesture-tip'))).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(find.text('6 tries left')).dy),
    );
    final ctx = tester.element(find.text(lockTile));
    expect(
      tester.widget<Text>(find.text(lockTile)).style?.color,
      Theme.of(ctx).colorScheme.primary,
    );
    // it was counted, and kept
    expect(appState.gestureTips.counts[Gesture.lockTile]!.shown, 1);
    final prefs = await SharedPreferences.getInstance();
    final kept = jsonDecode(prefs.getString('gestureTips')!) as Map;
    expect(kept['tip'], 'lockTile');
  });

  testWidgets('"got it" puts it away, and no other comes', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const ValueKey('gesture-tip-dismiss')));
    await tester.pump();
    expect(find.byKey(const ValueKey('gesture-tip')), findsNothing);
    expect(appState.gestureTips.counts[Gesture.lockTile]!.lastDismissed, 0);
  });

  testWidgets('using the gesture puts its tip away', (tester) async {
    await open(tester);
    // a tile tapped twice: its letter locks
    final tile = find.byKey(const ValueKey('tile-0-0'));
    await tester.tap(tile);
    await tester.pump();
    await tester.tap(tile);
    await tester.pump();
    expect(appState.gestureTips.counts[Gesture.lockTile]!.lastUsed, 0);
    expect(find.byKey(const ValueKey('gesture-tip')), findsNothing);
  });

  testWidgets('no tip within two games of the last', (tester) async {
    await open(
      tester,
      kept: {
        'gestureTips': jsonEncode({'games': 2, 'lastTip': 0}),
      },
    );
    expect(find.byKey(const ValueKey('gesture-tip')), findsNothing);
  });
}
