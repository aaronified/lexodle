// The achievements in each interface language (#282): every name and every
// level's text, and the page, its log and the popup on a narrow phone with
// large text.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/achievement_text.dart';
import 'package:lexodle/achievements_page.dart';
import 'package:lexodle/l10n/tr.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/medal.dart';
import 'package:lexodle/sheet_language.dart';
import 'package:lexodle/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(loadAppFonts);

  setUp(() async {
    enabledUiLangs = uiLangNames.keys.toList();
    sheetLanguage.reset();
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    appState.uiLang = null;
    appState.ach = {};
    await appState.load();
    appState.lex.veteran = true;
  });

  tearDown(() {
    enabledUiLangs = const ['en', 'es', 'fr', 'de'];
    appState.uiLang = null;
    appState.textSize = 1;
    appState.ach = {};
    applyUiLang(null);
  });

  test('every achievement and level has its text in every language', () {
    for (final code in uiLangNames.keys) {
      applyUiLang(code);
      for (final m in Medal.values) {
        expect(m.label, isNotEmpty, reason: '$code $m');
      }
      for (final a in allAchievements) {
        final levels = a.levels.isEmpty ? 1 : a.count;
        for (var i = 0; i < levels; i++) {
          final level = a.levels.isEmpty ? a : a.atLevel(i);
          final why = '$code ${a.id} level $i';
          // an unmapped id would show as itself, and ask for nothing
          expect(level.family, isNot(contains('_')), reason: why);
          expect(level.title, startsWith(level.family), reason: why);
          expect(level.description, isNotEmpty, reason: why);
          final text = '${level.title} ${level.description}';
          expect(text, isNot(matches(RegExp(r'[{}]|\bnull\b'))), reason: why);
        }
      }
    }
  });

  test('the English is as it was, the others are not it', () {
    Achievement of(String id) => achievementById(id)!;
    applyUiLang('en');
    expect(of('quartet_time').atLevel(1).description, contains('2:15'));
    expect(of('learn_words_equations').description, startsWith('practise an '));
    expect(of('learn_sequences_quartet').family, 'three words');
    applyUiLang('de');
    expect(of('wins').atLevel(1).title, 'siege silber');
    expect(of('collected').atLevel(3).description, contains('alle wörter'));
  });

  for (final code in uiLangNames.keys) {
    testWidgets('the achievements fit in $code', (tester) async {
      tester.view.physicalSize = const Size(360, 100000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      appState
        ..textSize = 3
        ..setUiLang(code);
      expect(appState.textScale, greaterThanOrEqualTo(1.35));
      // every row, some with levels earned and some with none
      final day = DateTime.now().toIso8601String().substring(0, 10);
      appState.ach = {
        for (final (i, a) in achievements.indexed)
          if (i.isEven)
            a.id: AchState(
              times: a.count,
              dates: List.filled(a.count, day),
              hits: List.filled(a.count, 2),
              value: 3,
            ),
      };

      Future<void> settle() async {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      Future<void> tap(String key) async {
        await tester.tap(find.byKey(ValueKey(key)).first);
        await settle();
      }

      Future<void> back() async {
        appNavigatorKey.currentState!.pop();
        await settle();
      }

      await tester.pumpWidget(const LexodleApp(initialRoute: '/'));
      await settle();
      appNavigatorKey.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const AchievementsPage()),
      );
      await settle();
      sheetLanguage.select(appState.lang);
      await settle();
      expect(find.text(tr.achTitle), findsOneWidget);
      await tap('lex-chip');
      for (final sort in ['closest', 'medal', 'a to z']) {
        await tap('sort-$sort');
      }
      // the popup of one of each shape
      for (final id in ['wins', 'language_mastery', 'daily_streak']) {
        await tap('$id-row');
        await back();
      }
      await tap('achievement-history');
      expect(find.text(tr.achColName), findsOneWidget);
      await back();
      appNavigatorKey.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const MasteryPage()),
      );
      await settle();
      expect(find.text(tr.achMasteryTitle), findsOneWidget);
    });
  }
}
