// The things every screen shares, so one screen cannot drift from the others:
// where a tab starts under the top bar, the side margin, the head of a sheet,
// and the dialog's fill, on a phone between Android's bars.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/app_shell.dart';
import 'package:lexodle/choose_dailies_sheet.dart';
import 'package:lexodle/daily_intro.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/page_sheet.dart';
import 'package:lexodle/profile_sheet.dart';
import 'package:lexodle/tonal.dart';
import 'package:lexodle/ui.dart';
import 'package:lexodle/ui_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fonts.dart';
import 'support/system_bars.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  setUp(() async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
  });

  void phone(WidgetTester tester, {Size size = const Size(411, 914)}) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    const bars = FakeViewPadding(top: systemBarTop, bottom: systemBarBottom);
    tester.view.padding = bars;
    tester.view.viewPadding = bars;
    addTearDown(tester.view.reset);
  }

  Future<void> show(WidgetTester tester, Widget home) async {
    await tester.pumpWidget(
      MaterialApp(theme: buildTheme(Brightness.dark), home: home),
    );
    await tester.pumpAndSettle();
  }

  Future<void> shell(WidgetTester tester, {required bool veteran}) async {
    phone(tester);
    appState.newUi = true;
    addTearDown(() => appState.newUi = false);
    appState.lex.veteran = veteran;
    appState.stats.played = veteran ? 40 : 4;
    await show(tester, const HomeSwitch());
  }

  Future<void> open(WidgetTester tester, String tab) async {
    await tester.tap(find.byKey(ValueKey('tab-$tab-button')));
    await tester.pumpAndSettle();
    // learn reads its word list from the assets first
    if (tab == 'learn') {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(seconds: 1)),
      );
      await tester.pumpAndSettle();
    }
  }

  const top = systemBarTop + topBarInset;

  /// The first thing on each tab starts at [top], [pageMargin] from the left.
  void startsWithTheRest(WidgetTester tester, Finder first) {
    final at = tester.getTopLeft(first);
    expect(at.dy, top, reason: '$first');
    expect(at.dx, pageMargin, reason: '$first');
  }

  testWidgets('every tab starts the same way under the top bar', (
    tester,
  ) async {
    await shell(tester, veteran: true);
    startsWithTheRest(tester, find.byKey(const ValueKey('today-count')));
    await open(tester, 'words');
    // the row of the two lists, its text at the margin; it starts 8 higher,
    // so that the text, centred in the row, starts with the other tabs'
    expect(tester.getTopLeft(find.byType(PageHeader)).dy, top - 8);
    final text = tester.getTopLeft(
      find.descendant(
        of: find.byKey(const ValueKey('words-tab-saved')),
        matching: find.byType(Text),
      ),
    );
    expect(text.dy, inInclusiveRange(top, top + 4));
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('words-tab-saved'))).dx,
      pageMargin,
    );
    await open(tester, 'learn');
    startsWithTheRest(tester, find.byKey(const ValueKey('learn-modes')));
    await open(tester, 'you');
    startsWithTheRest(tester, find.byKey(const ValueKey('you-chip')));
  });

  testWidgets('learn before its step starts at the same height', (
    tester,
  ) async {
    await shell(tester, veteran: false);
    await open(tester, 'learn');
    expect(tester.getTopLeft(find.byType(SectionLabel).first).dy, top);
  });

  testWidgets('the tabs leave the same room over the tab bar', (tester) async {
    await shell(tester, veteran: true);
    for (final tab in ['learn', 'you']) {
      await open(tester, tab);
      final list = tester.widget<ListView>(
        find.descendant(
          of: find.byKey(ValueKey('tab-$tab')),
          matching: find.byType(ListView),
        ),
      );
      final padding = list.padding!.resolve(TextDirection.ltr);
      final inset = MediaQuery.paddingOf(
        tester.element(find.byKey(ValueKey('tab-$tab'))),
      ).bottom;
      expect(padding.bottom, greaterThanOrEqualTo(tabEndGap), reason: tab);
      expect(padding.bottom - tabEndGap, anyOf(0, inset), reason: tab);
    }
  });

  testWidgets('a page sheet and a modal sheet have the same head', (
    tester,
  ) async {
    // no status bar here: a sheet stands under it
    await tester.binding.setSurfaceSize(const Size(411, 914));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final title = find.text('head');
    final cross = find.byKey(const ValueKey('sheet-close'));
    final body = find.byKey(const ValueKey('body'));
    const child = SizedBox(key: ValueKey('body'), height: 40);

    Future<(double, double, double, double)> measure(Widget sheet) async {
      await show(tester, Scaffold(body: Align(child: sheet)));
      final y = tester.getTopLeft(find.byWidget(sheet)).dy;
      return (
        tester.getTopLeft(title).dy - y,
        tester.getTopLeft(title).dx,
        tester.getCenter(cross).dy - y,
        tester.getTopLeft(body).dy - y,
      );
    }

    final modal = await measure(const SheetFrame(title: 'head', child: child));
    final page = await measure(
      const PageSheet(
        title: 'head',
        child: Align(alignment: Alignment.topCenter, child: child),
      ),
    );
    expect(modal.$1, closeTo(page.$1, .5), reason: 'title top');
    expect(modal.$2, pageMargin, reason: 'title left');
    expect(page.$2, pageMargin, reason: 'title left');
    expect(modal.$3, closeTo(page.$3, .5), reason: 'close cross');
    expect(modal.$4, closeTo(page.$4, .5), reason: 'first content');
  });

  group('no sheet runs under the status bar of a small phone', () {
    final sheets = <String, void Function(BuildContext)>{
      'profile': (c) => showProfileSheet(c),
      'choose dailies': (c) => showChooseDailies(c),
      'daily intro': (c) {
        appState.dailyIntroSeen = false;
        maybeShowDailyIntro(c, GameMode.classic);
      },
    };
    for (final e in sheets.entries) {
      testWidgets(e.key, (tester) async {
        phone(tester, size: const Size(360, 480));
        await show(
          tester,
          Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                onPressed: () => e.value(c),
                child: const Text('go'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('go'));
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(find.byType(BottomSheet)).dy,
          greaterThanOrEqualTo(systemBarTop),
        );
        // and its head is the one every sheet has
        expect(find.byType(SheetHeader), findsOneWidget);
      });
    }
  });

  testWidgets('a dialog\'s buttons show against its fill, in every theme', (
    tester,
  ) async {
    for (final theme in [
      buildTheme(Brightness.light),
      buildTheme(Brightness.dark),
      buildTheme(Brightness.dark, black: true),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const HairlineDialog(title: 'sure', children: []),
        ),
      );
      await tester.pumpAndSettle();
      final fill = tester.widget<Dialog>(find.byType(Dialog)).backgroundColor;
      final button = theme.outlinedButtonTheme.style!.backgroundColor!.resolve(
        {},
      );
      expect(fill, theme.extension<AppTones>()!.s1);
      expect(button, isNot(fill));
    }
  });
}
