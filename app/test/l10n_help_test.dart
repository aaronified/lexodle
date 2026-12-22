// The help area in each interface language (#282): how to play, the shortcuts,
// why a key is coloured, the reminders and the settings' sub-sections, on a
// narrow phone with large text.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/changelog.dart';
import 'package:lexodle/donate.dart';
import 'package:lexodle/help.dart';
import 'package:lexodle/key_why.dart';
import 'package:lexodle/l10n/tr.dart';
import 'package:lexodle/log_section.dart';
import 'package:lexodle/logic.dart' show Mark;
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/reminders.dart';
import 'package:lexodle/reminders_page.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/update_check.dart';
import 'package:lexodle/update_section.dart';
import 'package:lexodle/apk_install.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fonts.dart';

class _Scheduler implements NotificationScheduler {
  @override
  bool get supported => true;
  @override
  Future<bool> requestPermission() async => false;
  @override
  Future<void> replaceAll(List<PlannedNudge> plan) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  setUp(() async {
    enabledUiLangs = uiLangNames.keys.toList();
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    appState.uiLang = null;
    await appState.load();
  });

  tearDown(() {
    enabledUiLangs = const ['en', 'es', 'fr', 'de'];
    appState.uiLang = null;
    appState.textSize = 1;
    applyUiLang(null);
    Reminders.scheduler = const NoopScheduler();
  });

  Future<void> start(WidgetTester tester, String code) async {
    tester.view.physicalSize = const Size(360, 8000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    appState
      ..textSize = 3
      ..setUiLang(code);
    expect(appState.textScale, greaterThanOrEqualTo(1.35));
    await tester.pumpWidget(const LexodleApp(initialRoute: '/'));
    await tester.pumpAndSettle();
  }

  Future<void> push(WidgetTester tester, Widget page) async {
    appNavigatorKey.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => page),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  Future<void> back(WidgetTester tester) async {
    appNavigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
  }

  // the width a settings card leaves a section
  Widget section(Widget child) => Scaffold(
    body: ListView(
      padding: const EdgeInsets.symmetric(horizontal: 33),
      children: [child],
    ),
  );

  for (final code in uiLangNames.keys) {
    testWidgets('how to play and the key dialog fit in $code', (tester) async {
      await start(tester, code);
      appNavigatorKey.currentState!.pushNamed(Routes.howTo);
      await tester.pumpAndSettle();
      expect(find.text(tr.helpHeadMaths), findsOneWidget);
      expect(tester.takeException(), isNull);
      await back(tester);

      for (final mode in GameMode.values) {
        final context = appNavigatorKey.currentContext!;
        showModeHelp(context, mode, daily: true);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('help-dialog')), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '$code $mode');
        await back(tester);
      }

      showKeyWhy(
        appNavigatorKey.currentContext!,
        'e',
        keyLines(
          'e',
          ['geese'],
          [
            [for (var i = 0; i < 5; i++) Mark.absent],
          ],
        ).join('\n'),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('the shortcuts fit in $code', (tester) async {
      await start(tester, code);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text(tr.helpGestures), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    });

    testWidgets('the reminders fit in $code', (tester) async {
      Reminders.scheduler = _Scheduler();
      await start(tester, code);
      appState.setReminders(
        const ReminderSettings(
          on: true,
          available: true,
          reminders: [ReminderTime(), ReminderTime(minutes: 720)],
        ),
      );
      await push(tester, const RemindersPage());
      expect(find.text(tr.helpRemindMe), findsOneWidget);
      for (var i = 0; i < nudgeLines.length; i++) {
        await tester.tap(find.byKey(const ValueKey('reminders-another')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('the settings sub-sections fit in $code', (tester) async {
      await start(tester, code);
      await push(tester, section(const DonateSection()));
      await back(tester);
      await push(tester, section(const LogSection()));
      await tester.tap(find.byKey(const ValueKey('log-view')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await back(tester);
      await back(tester);

      final update = UpdateController(
        check: FixedReleaseCheck(
          const UpdateAvailable(
            ReleaseInfo(version: '99.0.0', apkUrl: 'u', apkName: 'a.apk'),
          ),
        ),
        installer: FixedApkInstaller(const []),
      );
      await update.checkNow();
      await push(tester, section(UpdateSection(controller: update)));
      expect(find.text(tr.helpUpdateUpdate), findsOneWidget);
      await back(tester);

      showUpdateToast('99.0.0');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      appMessengerKey.currentState!.removeCurrentSnackBar();

      showChangelog(appNavigatorKey.currentContext!, const ['a change']);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  test('a change of language changes the words of a nudge', () {
    applyUiLang('en');
    final en = nudgeText(0, 'classic', 2, 1);
    expect(
      en.$1,
      'your 2 day classic streak is looking at the door with a suitcase',
    );
    expect(en.$2, endsWith(' · +1 more waiting'));
    applyUiLang('de');
    expect(nudgeText(0, 'classic', 2, 1).$1, contains('2 tage'));
  });
}
