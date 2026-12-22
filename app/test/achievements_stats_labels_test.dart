import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/achievements_page.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/sheet_language.dart';
import 'package:lexodle/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(loadAppFonts);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    sheetLanguage.reset();
    appState.lang = 'en';
    appState.ach = {};
    appState.stats = Stats()
      ..streak = 3
      ..bestStreak = 12;
  });

  for (final scale in [1.0, 1.35]) {
    testWidgets(
      'the header counts win streak and best run at 360 wide, text $scale',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 640));
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: const AchievementsPage(),
            onGenerateRoute: onGenerateRoute,
          ),
        );
        await tester.runAsync(() => Future.delayed(const Duration(seconds: 1)));
        await tester.pump();
        sheetLanguage.select(appState.lang);
        await tester.pump();

        // the old labels are gone; the two that count wins in a row are named so
        expect(find.text('streak'), findsNothing);
        expect(find.text('best'), findsNothing);
        expect(find.text('win streak'), findsOneWidget);
        expect(find.text('best run'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
