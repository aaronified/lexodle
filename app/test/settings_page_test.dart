import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/changelog.dart';
import 'package:lexodle/colour_vision.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/reminders.dart';
import 'package:lexodle/settings_page.dart';
import 'package:lexodle/ui_kit.dart';
import 'package:lexodle/update_check.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
  });

  Future<void> show(WidgetTester tester, {required bool newUi}) async {
    appState.newUi = newUi;
    await tester.binding.setSurfaceSize(const Size(420, 3600));
    // a fresh tree each time: the page is const, so it would not rebuild
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
    await tester.pump();
  }

  void games(int n) {
    appState.stats.played = n;
    appState.lex.veteran = false;
  }

  Finder caption(String t) =>
      find.descendant(of: find.byType(SectionLabel), matching: find.text(t));
  Finder key(String k) => find.byKey(ValueKey(k));

  Future<void> open(WidgetTester tester, String row) async {
    await tester.ensureVisible(key(row));
    await tester.tap(key(row));
    await tester.pumpAndSettle();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.tap(key('popup-close'));
    await tester.pumpAndSettle();
  }

  testWidgets('settings is one page: language, then the groups in order', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    games(500);
    await show(tester, newUi: true);
    expect(find.byKey(const ValueKey('new-look')), findsNothing);
    double top(Finder f) => tester.getTopLeft(f).dy;
    final order = [
      key('settings-language'),
      caption('appearance'),
      key('theme-black'),
      key('contrast-switch'),
      key('textsize-0'),
      key('vision-preview'),
      caption('play'),
      key('haptics-switch'),
      key('sound-switch'),
      key('settings-row-reminders'),
      key('settings-row-squish'),
      caption('app and data'),
      key('settings-row-backup'),
      key('settings-row-updates'),
      key('settings-row-log'),
      caption('about'),
      key('settings-row-whatsnew'),
      key('licences-button'),
      key('settings-row-support'),
      key('settings-version'),
    ];
    for (var i = 1; i < order.length; i++) {
      expect(top(order[i]), greaterThan(top(order[i - 1])), reason: '$i');
    }
    expect(key('settings-button'), findsNothing);
    expect(find.text('version $appVersion'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('each popup opens over the settings and closes back to them', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    games(500);
    await show(tester, newUi: true);
    for (final (row, inside) in [
      ('settings-language', 'lang-linked'),
      ('settings-row-squish', 'squish-preview'),
      ('settings-row-backup', 'backup-download'),
      ('settings-row-updates', 'update-check'),
      ('settings-row-log', 'log-view'),
      ('settings-row-support', 'donate-id'),
    ]) {
      expect(key(inside), findsNothing, reason: row);
      await open(tester, row);
      expect(key(inside), findsOneWidget, reason: row);
      await close(tester);
      expect(key(inside), findsNothing, reason: row);
      expect(find.byType(SettingsPage), findsOneWidget, reason: row);
    }
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a switch for each mode in the squish popup', (tester) async {
    games(500);
    await show(tester, newUi: true);
    await open(tester, 'settings-row-squish');
    // (the rows of liar and blitz stay whole)
    for (final m in GameMode.standard) {
      expect(
        key('squish-switch-${m.name}'),
        m.scored ? findsOneWidget : findsNothing,
      );
    }
    expect(appState.squishIn(GameMode.classic), isFalse);
    addTearDown(() => appState.setSquishIn(GameMode.classic, false));
    await tester.tap(key('squish-switch-classic'));
    await tester.pumpAndSettle();
    expect(appState.squishIn(GameMode.classic), isTrue);
    expect(appState.squishIn(GameMode.quartet), isTrue);
    expect(
      find.text('${GameMode.classic.label}: past rows thin'),
      findsOneWidget,
    );
    await tester.tap(key('squish-switch-classic'));
    await tester.pumpAndSettle();
    expect(appState.squishIn(GameMode.classic), isFalse);
    expect(find.text('${GameMode.classic.label}: full rows'), findsOneWidget);
  });

  testWidgets('the colour vision swiper goes round the five', (tester) async {
    games(500);
    addTearDown(() => appState.setColourVision(ColourVision.off));
    await show(tester, newUi: true);
    for (final v in [...ColourVision.values.skip(1), ColourVision.off]) {
      await tester.tap(key('vision-next'));
      await tester.pumpAndSettle();
      expect(appState.colourVision, v);
    }
    await tester.tap(key('vision-previous'));
    await tester.pumpAndSettle();
    expect(appState.colourVision, ColourVision.monochromacy);
    await tester.fling(key('vision-swiper'), const Offset(-200, 0), 800);
    await tester.pumpAndSettle();
    expect(appState.colourVision, ColourVision.off);
  });

  testWidgets('one language for both, or one each', (tester) async {
    games(500);
    addTearDown(() {
      appState.setLangsLinked(true);
      appState.setup(lang: 'en');
      appState.setUiLang(null);
    });
    await show(tester, newUi: true);
    await tester.runAsync(WordBank.languages);
    appState.setLangsLinked(true);
    await open(tester, 'settings-language');
    // one list: the app and the puzzles move together
    expect(key('lang-tab-app'), findsNothing);
    expect(key('lang-switcher'), findsOneWidget);
    await open(tester, 'uilang-de');
    expect(appState.uiLang, 'de');
    expect(appState.lang, 'de');
    expect(appState.playLangs, contains('de'));
    await open(tester, 'uilang-phone');
    expect(appState.uiLang, isNull);
    expect(appState.lang, 'en');
    // apart: a list each
    await open(tester, 'lang-linked');
    expect(appState.langsLinked, isFalse);
    expect(key('lang-switcher'), findsNothing);
    await open(tester, 'uilang-fr');
    expect(appState.uiLang, 'fr');
    expect(appState.lang, 'en');
    await open(tester, 'lang-tab-puzzles');
    expect(key('uilang-phone'), findsNothing);
    expect(key('lang-switcher'), findsOneWidget);
    await open(tester, 'puzzlelang-es');
    expect(appState.lang, 'es');
    expect(appState.uiLang, 'fr');
  });

  testWidgets('reminders open at game 2, support at game 7', (tester) async {
    Finder reminders() => key('settings-row-reminders');
    games(0);
    await show(tester, newUi: true);
    expect(reminders(), findsNothing);
    expect(caption('appearance'), findsOneWidget);
    expect(key('settings-row-backup'), findsOneWidget);
    expect(key('settings-row-whatsnew'), findsOneWidget);
    games(1);
    await show(tester, newUi: true);
    expect(reminders(), findsNothing);
    games(2);
    await show(tester, newUi: true);
    expect(reminders(), findsOneWidget);
    games(6);
    await show(tester, newUi: true);
    expect(find.text('support lexodle'), findsNothing);
    games(7);
    await show(tester, newUi: true);
    expect(find.text('support lexodle'), findsOneWidget);
  });

  testWidgets('where reminders cannot be scheduled, there is no row', (
    tester,
  ) async {
    // the web (and a desktop) has nothing to schedule with
    Reminders.scheduler = const NoopScheduler();
    addTearDown(() => Reminders.scheduler = LocalNotificationScheduler());
    games(500);
    await show(tester, newUi: true);
    expect(key('settings-row-reminders'), findsNothing);
    // the rest of the play card stays
    expect(key('haptics-switch'), findsOneWidget);
    expect(key('sound-switch'), findsOneWidget);
    expect(key('settings-row-squish'), findsOneWidget);
  });

  testWidgets('one backup action off the phone: download, no downloads copy', (
    tester,
  ) async {
    games(500);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await show(tester, newUi: true);
    await open(tester, 'settings-row-backup');
    expect(key('backup-downloads'), findsOneWidget);
    await close(tester);
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    await show(tester, newUi: true);
    await open(tester, 'settings-row-backup');
    expect(key('backup-downloads'), findsNothing);
    expect(key('backup-download'), findsOneWidget);
    expect(key('backup-upload'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('the what is new row shows the changelog', (tester) async {
    games(0);
    await show(tester, newUi: true);
    final row = find.byKey(const ValueKey('settings-row-whatsnew'));
    expect(row, findsOneWidget);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsOneWidget);
    // the repository's list is empty, so the row says so; the release workflow
    // fills the list before it runs the tests, and then the row opens it
    final lines = await tester.runAsync(loadChangelog) ?? const <String>[];
    if (lines.isEmpty) {
      expect(find.text(noChangelogText), findsOneWidget);
    } else {
      expect(find.byType(ChangelogSheet), findsOneWidget);
    }
  });
}
