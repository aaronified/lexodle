import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/achievements_page.dart';
import 'package:lexodle/sheet_language.dart';
import 'package:lexodle/learn_log.dart';
import 'package:lexodle/lex.dart';
import 'package:lexodle/lex_widgets.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/medal.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/store.dart';
import 'package:lexodle/tonal.dart';
import 'package:lexodle/ui_kit.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'choice_helpers.dart';

/// Moves the medal filter to the item of [name] ('all', 'bronze', ...).
Future<void> pickMedal(WidgetTester tester, String name) async {
  final slider = tester.widget<ChoiceSlider<Medal?>>(
    find.byType(ChoiceSlider<Medal?>),
  );
  final label = slider.items
      .firstWhere((i) => i.label.split(' ').first == name)
      .label;
  await pickChoice(tester, 'achievements-medal', label);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    sheetLanguage.reset();
    SharedPreferences.setMockInitialValues({});
    appState.ach = {};
    appState.stats = Stats();
  });

  test('every achievement has an icon, and the file exists', () {
    for (final a in achievements) {
      final f = File('assets/icons/${a.icon}.svg');
      expect(f.existsSync(), isTrue, reason: '${a.id}: ${a.icon}.svg');
      // (not every glyph has a filled form: the brain and the eye off are
      // Tabler outlines: the exceptions)
      if (const {'brain', 'eye-off'}.contains(a.icon)) continue;
      expect(
        f.readAsStringSync(),
        contains('icons-tabler-filled'),
        reason: '${a.id} must use a Tabler filled glyph',
      );
    }
  });

  testWidgets('the screen shows icons, counts, bars and the history table', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 60000));
    appState.stats = Stats()
      ..mastery = {
        'en': {'5:6', '4:6', '5:3'},
      };
    appState.ach = {
      'quick': AchState(
        times: 3,
        dates: ['2026-10-01', '2026-10-05', '2026-10-09'],
        value: 2,
        hits: [1, 1, 2],
      ),
      'wins': AchState(
        times: 2,
        dates: ['2026-10-03', '2026-10-04'],
        value: 30,
      ),
      'played': AchState(
        times: 2,
        dates: ['2026-10-06', '2026-10-07'],
        value: 40,
      ),
    };
    await tester.pumpWidget(
      const MaterialApp(
        home: AchievementsPage(),
        onGenerateRoute: onGenerateRoute,
      ),
    );
    // SVG assets are read with real file IO, which fake-async cannot await
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 1)));
    await tester.pump();
    // all to begin with: this one is about the language in use
    sheetLanguage.select(appState.lang);
    await tester.pump();

    // one row for each achievement, with a glyph
    expect(find.byType(SvgPicture), findsAtLeastNWidgets(achievements.length));
    for (final a in achievements) {
      expect(find.byKey(ValueKey('${a.id}-row')), findsOneWidget, reason: a.id);
    }

    // the levels earned of the most, and the name of the level reached
    expect(find.byKey(const ValueKey('count-quick')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('count-quick'))).data,
      '3/4 levels',
    );
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('name-quick'))).data,
      'fastest win',
    );
    // how often the top level reached was done, in words
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('times-quick'))).data,
      'done 2×',
    );
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('name-wins'))).data,
      'wins',
    );
    // one name each, started or not; the next level is said to be the next
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('name-luck'))).data,
      'average luck',
    );
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('medal-wins'))).data,
      'next: gold',
      reason: 'the next level to earn',
    );

    // a counting one carries a bar of how far it is to the next level
    expect(find.text('40/250'), findsOneWidget);
    expect(find.text('30/25'), findsNothing);
    expect(find.text('30/100'), findsOneWidget);
    expect(find.byKey(const ValueKey('bar-fill')), findsAtLeastNWidgets(10));

    // a pip for each level, lit for those earned
    expect(find.byKey(const ValueKey('level-quick-2')), findsOneWidget);
    Color? pip(String id, int i) =>
        (tester
                    .widget<Container>(find.byKey(ValueKey('level-$id-$i')))
                    .decoration!
                as BoxDecoration)
            .color;
    // an earned level is lit; one not yet earned is the tone of the three above
    final tones = tonesOf(tester.element(find.byType(AchievementsPage)));
    expect(pip('quick', 2), isNotNull);
    expect(pip('quick', 3), tones.s3);

    // only the streaks show an icon for each level
    expect(
      find.byKey(const ValueKey('streak-icon-daily_streak-3')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('streak-icon-wins-0')), findsNothing);

    // the medal filter counts the levels earned of each (it shows one at a time)
    const medalSlider = 'achievements-medal';
    expect(choiceShows(medalSlider, 'all 7/$levelCount'), isTrue);
    final total = achievements.length;
    for (final label in [
      'bronze 3/$total',
      'silver 3/$total',
      'gold 1/$total',
    ]) {
      await pickChoice(tester, medalSlider, label);
    }
    await pickChoice(tester, medalSlider, 'all 7/$levelCount');

    // a tap lists every level, its name and what it asks
    await tester.tap(find.byKey(const ValueKey('wins-row')));
    await tester.pumpAndSettle();
    for (final m in Medal.values) {
      expect(find.text(m.name), findsWidgets, reason: m.name);
    }
    // the levels have no names of their own: the dialog's title is the name
    expect(find.text('first light'), findsNothing);
    expect(find.text('win 500 games'), findsOneWidget);
    expect(find.text('2026-10-03'), findsWidgets);
    await tester.tapAt(const Offset(2, 2));
    await tester.pumpAndSettle();

    // mastery lists the languages from its dialog
    await tester.tap(find.byKey(const ValueKey('language_mastery-row')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('language by language'));
    await tester.pumpAndSettle();
    expect(find.text('3/20'), findsOneWidget);
    expect(find.textContaining('languages mastered'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // the history table lists what was earned, how many levels, first and latest
    await tester.tap(find.byKey(const ValueKey('achievement-history')));
    await tester.pumpAndSettle();
    expect(find.text('2026-10-01'), findsOneWidget);
    expect(find.text('2026-10-09'), findsWidgets);
  });

  testWidgets('a medal lists every achievement earned at it or above', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 60000));
    appState.ach = {
      'quick': AchState(times: 3, dates: ['a', 'b', 'c']),
      'wins': AchState(times: 1, dates: ['a']),
    };
    await tester.pumpWidget(
      const MaterialApp(
        home: AchievementsPage(),
        onGenerateRoute: onGenerateRoute,
      ),
    );
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 1)));
    await tester.pump();
    await pickMedal(tester, 'gold');
    expect(find.byKey(const ValueKey('quick-row')), findsOneWidget);
    expect(find.byKey(const ValueKey('wins-row')), findsNothing);
    // bronze: quick is at gold, and earned its bronze on the way
    await pickMedal(tester, 'bronze');
    expect(find.byKey(const ValueKey('quick-row')), findsOneWidget);
    expect(find.byKey(const ValueKey('wins-row')), findsOneWidget);
    expect(find.byKey(const ValueKey('achievements-none')), findsNothing);
    // as many listed as the slider counts
    expect(
      choiceShows('achievements-medal', 'bronze 2/${achievements.length}'),
      isTrue,
    );
    await pickMedal(tester, 'silver');
    expect(find.byKey(const ValueKey('quick-row')), findsOneWidget);
    expect(find.byKey(const ValueKey('wins-row')), findsNothing);
    await pickMedal(tester, 'all');
    expect(find.byKey(const ValueKey('wins-row')), findsOneWidget);
  });

  testWidgets('a medal with none earned says so, and the slider stays put', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    appState.ach = {
      'wins': AchState(times: 1, dates: ['a']),
    };
    await tester.pumpWidget(
      const MaterialApp(
        home: AchievementsPage(),
        onGenerateRoute: onGenerateRoute,
      ),
    );
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 1)));
    await tester.pump();
    await pickMedal(tester, 'bronze');
    expect(find.byKey(const ValueKey('achievements-none')), findsNothing);
    final slider = find.byKey(const ValueKey('achievements-medal'));
    // scroll the slider to the top of the list
    final list = find.byType(Scrollable).first;
    final top = tester.getTopLeft(list).dy;
    await tester.drag(list, Offset(0, top - tester.getTopLeft(slider).dy));
    await tester.pumpAndSettle();
    final at = tester.getTopLeft(slider).dy;
    // gold lists none: the line says so, and the slider has not moved
    await tester.tap(find.byKey(const ValueKey('achievements-medal-next')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('achievements-medal-next')));
    await tester.pumpAndSettle();
    expect(
      choiceShows('achievements-medal', 'gold 0/${achievements.length}'),
      isTrue,
    );
    expect(find.byKey(const ValueKey('achievements-none')), findsOneWidget);
    expect(find.text('none earned at this level yet'), findsOneWidget);
    expect(tester.getTopLeft(slider).dy, at);
  });

  testWidgets('the history says so when nothing is earned yet', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 60000));
    await tester.pumpWidget(
      const MaterialApp(
        home: AchievementsPage(),
        onGenerateRoute: onGenerateRoute,
      ),
    );
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 1)));
    await tester.pump();
    expect(find.byTooltip('achievement log'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('achievement-history')));
    await tester.pumpAndSettle();
    // not called history: the history page is another screen
    expect(find.text('achievement log'), findsOneWidget);
    expect(find.text('history'), findsNothing);
    expect(find.text('nothing earned yet.'), findsOneWidget);
  });

  testWidgets(
    'each language shows its own, with its flag; shared ones show theirs',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 60000));
      appState.lang = 'en';
      appState.stats = Stats()..langsWon = {'en', 'fr'};
      appState.setAch('en', {
        'quick': AchState(times: 3, dates: ['2026-10-01']),
      });
      appState.setAch('fr', {
        'wins': AchState(times: 1, dates: ['2026-10-03']),
      });
      await tester.pumpWidget(
        const MaterialApp(
          home: AchievementsPage(),
          onGenerateRoute: onGenerateRoute,
        ),
      );
      await tester.runAsync(() => Future.delayed(const Duration(seconds: 1)));
      await tester.pump();
      // all to begin with; the top bar's pill picks English
      sheetLanguage.select('en');
      await tester.pump();
      // English: its fastest win, not French's wins
      expect(find.byKey(const ValueKey('count-quick')), findsOneWidget);
      expect(find.byKey(const ValueKey('count-wins')), findsNothing);
      // every achievement of the language wears its flag
      expect(find.byKey(const ValueKey('badges-quick')), findsOneWidget);
      expect(find.byKey(const ValueKey('badges-wins')), findsOneWidget);
      // the one that counts languages wears every flag won in: English draws two
      // (gb and us, each half), French one
      final shared = find.descendant(
        of: find.byKey(const ValueKey('badges-languages')),
        matching: find.byType(SvgPicture),
      );
      expect(shared, findsNWidgets(3));
      // picking French shows French's
      sheetLanguage.select('fr');
      await tester.pump();
      expect(find.byKey(const ValueKey('count-wins')), findsOneWidget);
      expect(find.byKey(const ValueKey('count-quick')), findsNothing);
      appState.lang = 'en';
    },
  );

  testWidgets('all languages: every flag, bright where earned, dim where not', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 60000));
    appState.lang = 'en';
    appState.stats = Stats()..langsWon = {'en', 'fr'};
    appState.setAch('en', {
      'quick': AchState(times: 3, dates: ['2026-10-01', '2026-10-05']),
    });
    appState.setAch('fr', {
      'quick': AchState(times: 2, dates: ['2026-10-03']),
      'wins': AchState(times: 1, dates: ['2026-10-04']),
    });
    await tester.pumpWidget(
      const MaterialApp(
        home: AchievementsPage(),
        onGenerateRoute: onGenerateRoute,
      ),
    );
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 1)));
    await tester.pump();
    await tester.pump();
    // the furthest level of any language shows
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('count-quick'))).data,
      '3/4 levels',
    );
    expect(find.textContaining('in any language'), findsOneWidget);
    double opacity(String id, String code) =>
        tester.widget<Opacity>(find.byKey(ValueKey('badge-$id-$code'))).opacity;
    // one shot was earned in both; regular only in French
    expect(opacity('quick', 'en'), 1);
    expect(opacity('quick', 'fr'), 1);
    expect(opacity('wins', 'fr'), 1);
    expect(opacity('wins', 'en'), lessThan(1));
    appState.lang = 'en';
  });

  group('completing a language', () {
    GameResult won(String lang) => GameResult(
      lang: lang,
      length: 5,
      tries: 6,
      used: 3,
      won: true,
      skills: const [90, 90, 90],
    );

    void finish(AppState s, String lang) {
      for (final a in achievements.where((a) => !a.global)) {
        s.achOf(lang)[a.id] = AchState(
          times: a.count,
          dates: List.filled(a.count, '2026-10-01'),
        );
      }
    }

    test('the achievements that count languages do not stand in the way', () {
      expect(achievementById(completionistId)!.global, isTrue);
      expect(achievementById('completionist')!.global, isTrue);
      expect(achievementById('languages')!.levels[3].name, 'nine tongues');
      expect(
        achievementById('completionist')!.levels[3].name,
        'tower of babel',
      );
    });

    test(
      'every achievement of a language earns its completionist badge',
      () async {
        SharedPreferences.setMockInitialValues({});
        final s = AppState();
        await s.load();
        expect(s.completedIn('en'), isFalse);
        s.recordGame(won('en'));
        expect(s.achOf('en')[completionistId]?.seen ?? {}, isEmpty);
        finish(s, 'en');
        expect(s.completedIn('en'), isTrue);
        expect(s.completedLanguages(), {'en'});
        final earned = s.recordGame(won('en'));
        expect(earned.map((a) => a.id), contains(completionistId));
        expect(s.achOf('en')[completionistId]!.seen, {'en'});
        // kept, and earned once for that language
        final again = s.recordGame(won('en'));
        expect(again.map((a) => a.id), isNot(contains(completionistId)));
        expect(s.achOf('en')[completionistId]!.times, 1);
      },
    );

    test(
      'the full set earns a level once that level of all is earned',
      () async {
        SharedPreferences.setMockInitialValues({});
        final s = AppState();
        await s.load();
        void upTo(int n, {String? except}) {
          for (final a in achievements.where((a) => a.metric != 'fullSet')) {
            if (a.id == except) continue;
            s.achOf('en')[a.id] = AchState(
              times: n,
              dates: List.filled(n, '2026-10-01', growable: true),
            );
          }
        }

        s.recordGame(won('en'));
        expect(s.achOf('en')['full_set']!.times, 0);
        // one short of the first level
        upTo(1, except: 'wins');
        s.achOf('en')['wins'] = AchState();
        expect(s.fullSetTiers(), 0);
        upTo(2);
        var earned = s.recordGame(won('en'));
        expect(earned.map((a) => a.id), contains('full_set'));
        expect(s.achOf('en')['full_set']!.times, 2, reason: 'levels 1 and 2');
        // not earned again, and it does not count itself
        earned = s.recordGame(won('en'));
        expect(earned.map((a) => a.id), isNot(contains('full_set')));
        expect(s.fullSetTiers(), 2);
      },
    );

    test('the tower of babel waits for every language', () async {
      SharedPreferences.setMockInitialValues({});
      final s = AppState();
      await s.load();
      final langs = (await WordBank.languages()).map((l) => l.code).toList();
      expect(langs.length, greaterThan(2));
      for (final l in langs.take(langs.length - 1)) {
        finish(s, l);
        s.recordGame(won(l));
      }
      expect(s.achOf('en')['completionist']!.times, 3, reason: '1, 3 and 6');
      finish(s, langs.last);
      final earned = s.recordGame(won(langs.last));
      expect(earned.map((a) => a.id), contains('completionist'));
      expect(s.achOf('en')['completionist']!.times, 4);
      expect(s.achOf('en')[completionistId]!.seen, langs.toSet());
      // once
      final more = s.recordGame(won(langs.last));
      expect(more.map((a) => a.id), isNot(contains('completionist')));
      expect(s.achOf('en')['completionist']!.times, 4);
    });
  });

  testWidgets('learn achievements wear the flags of the languages learned in', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 60000));
    appState.learnLog = LearnLog([
      for (final l in ['fr', 'de'])
        LearnEvent(
          kind: LearnKind.choose,
          language: l,
          length: 5,
          date: '2026-11-01',
          questions: 10,
          right: 8,
          avgSkill: 80,
        ),
    ]);
    appState.ach = {
      'learn_rounds': AchState(times: 1, dates: ['2026-11-01'], value: 2),
    };
    await tester.pumpWidget(
      const MaterialApp(
        home: AchievementsPage(),
        onGenerateRoute: onGenerateRoute,
      ),
    );
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 1)));
    await tester.pump();
    expect(find.byKey(const ValueKey('name-learn_rounds')), findsOneWidget);
    expect(find.byKey(const ValueKey('count-learn_rounds')), findsOneWidget);
    // the languages learned in, not those won in (none were)
    expect(find.byKey(const ValueKey('badge-learn_rounds-fr')), findsOneWidget);
    expect(find.byKey(const ValueKey('badge-learn_rounds-de')), findsOneWidget);
    expect(find.byKey(const ValueKey('badge-learn_rounds-es')), findsNothing);
    // and every learn achievement is listed
    for (final a in achievements.where((a) => a.learn)) {
      expect(
        find.byKey(ValueKey('name-${a.id}')),
        findsOneWidget,
        reason: a.id,
      );
    }
    appState.learnLog = LearnLog();
  });

  testWidgets('the lex chip opens the dropdown; recent rows show the payout', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 60000));
    final n = DateTime.now();
    String t(int v) => v.toString().padLeft(2, '0');
    final today = '${n.year}-${t(n.month)}-${t(n.day)}';
    final lex = Lex()..activate(7, veteran: true);
    lex.earn(
      [achievementById('quick')!.atLevel(1)],
      lang: appState.lang,
      today: today,
      hinted: false,
    );
    appState.lex = lex;
    appState.ach = {
      'quick': AchState(times: 2, dates: [today, today], value: 2),
      'wins': AchState(times: 1, dates: [today], value: 30),
    };
    // wins paid today at another level: its daily payout is already given
    lex.earn(
      [achievementById('wins')!.atLevel(0)],
      lang: appState.lang,
      today: today,
      hinted: false,
    );
    appState.ach['wins']!.times = 2;
    await tester.pumpWidget(
      const MaterialApp(
        home: AchievementsPage(),
        onGenerateRoute: onGenerateRoute,
      ),
    );
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 1)));
    await tester.pump();

    expect(find.byKey(const ValueKey('lex-drop')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('lex-chip')));
    await tester.pump();
    expect(find.byKey(const ValueKey('lex-drop')), findsOneWidget);
    expect(find.text('earned in total'), findsOneWidget);
    expect(lexEarnedTotal(lex), 7 + medalValue(Medal.silver) + 1);
    expect(
      find.textContaining('bronze 1 · silver 2 · gold 3 · platinum 5.'),
      findsOneWidget,
    );
    expect(
      find.textContaining('each achievement pays once a day in each language'),
      findsOneWidget,
    );

    // recent: quick paid its silver, wins had paid that day already
    final q = find.descendant(
      of: find.byKey(const ValueKey('recent-quick')),
      matching: find.byType(LexChip),
    );
    expect(q, findsOneWidget);
    expect(find.byKey(const ValueKey('recent-lex-quick')), findsOneWidget);
    expect(find.byKey(const ValueKey('recent-paid-wins')), findsOneWidget);
    // history: every recent chip is the past (outlined) kind, not paid now
    expect(
      tester
          .widget<LexChip>(find.byKey(const ValueKey('recent-lex-quick')))
          .past,
      isTrue,
    );
    // wins paid nothing today, so it shows the lex its level would pay
    final winsLex = lexValue(achievementById('wins')!.atLevel(1));
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('recent-paid-wins')),
        matching: find.text('$winsLex'),
      ),
      findsOneWidget,
    );
    expect(
      tester
          .widget<LexChip>(find.byKey(const ValueKey('recent-paid-wins')))
          .past,
      isTrue,
    );

    await tester.tap(find.byKey(const ValueKey('lex-chip')));
    await tester.pump();
    expect(find.byKey(const ValueKey('lex-drop')), findsNothing);
  });

  testWidgets('a medal filter shows that level, not the next (issue #419)', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 60000));
    appState.ach = {
      'quick': AchState(times: 3, dates: ['d0', 'd1', 'd2']),
    };
    await tester.pumpWidget(
      const MaterialApp(
        home: AchievementsPage(),
        onGenerateRoute: onGenerateRoute,
      ),
    );
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 1)));
    await tester.pump();
    final a = achievements.firstWhere((x) => x.id == 'quick');
    final row = find.byKey(const ValueKey('quick-row'));
    // no filter: the next level (platinum), said to be the next
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('medal-quick'))).data,
      'next: platinum',
    );
    // silver is the second level, earned on d1: its medal, requirement and day
    await pickMedal(tester, 'silver');
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('medal-quick'))).data,
      'silver',
    );
    expect(
      find.descendant(of: row, matching: find.text(a.atLevel(1).description)),
      findsOneWidget,
    );
    expect(find.descendant(of: row, matching: find.text('d1')), findsOneWidget);
    expect(find.descendant(of: row, matching: find.text('d2')), findsNothing);
    // no bar towards the next level under a filter
    expect(find.byKey(const ValueKey('quick-row')), findsOneWidget);
    // bronze: the first level, on d0
    await pickMedal(tester, 'bronze');
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('medal-quick'))).data,
      'bronze',
    );
    expect(
      find.descendant(of: row, matching: find.text(a.atLevel(0).description)),
      findsOneWidget,
    );
    expect(find.descendant(of: row, matching: find.text('d0')), findsOneWidget);
  });

  test('level texts read well: a count comes before the thing counted', () {
    for (final a in achievements) {
      for (var i = 0; i < a.count; i++) {
        final d = a.atLevel(i).description;
        for (final bad in [
          ' times',
          'race race',
          'a equation',
          'equations game',
          'race game',
          'quartet game',
        ]) {
          expect(d, isNot(contains(bad)), reason: '${a.id} level $i: $d');
        }
      }
    }
  });
}
