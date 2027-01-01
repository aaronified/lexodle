// The interface language (#282): the arb fragments and their merged files, the
// choice of language and what keeps it, and the settings page in each language
// on a narrow phone with large text.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/backup.dart';
import 'package:lexodle/l10n/tr.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/settings_page.dart';
import 'package:lexodle/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../tools/l10n_tables.dart';
import '../tools/merge_arb.dart';
import 'support/fonts.dart';

class _PickedBackup implements BackupIO {
  _PickedBackup(this.text);
  final String text;

  @override
  Future<bool> save(String fileName, Uint8List bytes) async => true;

  @override
  Future<BackupFile?> pick() async =>
      BackupFile('b.json', Uint8List.fromList(utf8.encode(text)));
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  void phone(List<Locale> locales) {
    binding.platformDispatcher.localesTestValue = locales;
    addTearDown(binding.platformDispatcher.clearLocalesTestValue);
  }

  setUp(() async {
    enabledUiLangs = uiLangNames.keys.toList();
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    appState.uiLang = null;
    await appState.load();
  });

  tearDown(() {
    enabledUiLangs = const ['en'];
    appState.uiLang = null;
    applyUiLang(null);
  });

  group('the arb files', () {
    test('the merged files are what the fragments give', () {
      final r = mergeArb(Directory(sourceDir));
      expect(r.problems, isEmpty);
      for (final e in r.files.entries) {
        expect(
          File('$mergedDir/app_${e.key}.arb').readAsStringSync(),
          e.value,
          reason: 'stale: run "dart run tools/merge_arb.dart" in app/',
        );
      }
    });

    test('the tables of plain strings are what the fragments give', () {
      final r = mergeArb(Directory(sourceDir));
      final t = l10nTables(arbLangs, r.files);
      expect(t.problems, isEmpty);
      expect(t.files, hasLength(arbLangs.length + 2));
      for (final e in t.files.entries) {
        expect(
          File(e.key).readAsStringSync(),
          e.value,
          reason: 'stale: run "dart run tools/merge_arb.dart" in app/',
        );
      }
      // no table of a language that is gone
      expect(
        Directory(tablesDir).listSync().map((f) => f.path).toSet(),
        t.files.keys.where((k) => k.startsWith(tablesDir)).toSet(),
      );
    });

    test('a duplicate, a missing key and other placeholders are found', () {
      final dir = Directory.systemTemp.createTempSync('arb');
      addTearDown(() => dir.deleteSync(recursive: true));
      void write(String name, String text) =>
          File('${dir.path}/$name').writeAsStringSync(text);
      write('a_en.arb', '{"one": "1", "two": "{n}", "one": "again"}');
      write('b_en.arb', '{"two": "{n}", "three": "3"}');
      write('a_es.arb', '{"one": "1", "two": "{m}", "extra": "x"}');
      write('a_fr.arb', '{"one": "1", "two": "{n}", "three": "3"}');
      write('a_de.arb', '{"one": "1", "two": "{n}", "three": "3"}');
      for (final l in arbLangs.skip(4)) {
        write('a_$l.arb', '{"one": "1", "two": "{n}", "three": "3"}');
      }
      expect(
        mergeArb(dir).problems,
        unorderedEquals([
          'a_en.arb: duplicate key one',
          'b_en.arb: duplicate key two',
          'es: missing three',
          'es: two has placeholders {m}, English has {n}',
          'es: extra is not in English',
        ]),
      );
    });

    test('the words of a plural branch are not placeholders', () {
      expect(placeholders('{n, plural, one{game} other{{n} games of {who}}}'), {
        'n',
        'who',
      });
    });

    test('plurals and English are as before', () {
      expect(tr.settingsGames(1), '1 game');
      expect(tr.settingsGames(0), '0 games');
      expect(tr.settingsLevels(2000), '2000 levels');
    });
  });

  group('the choice', () {
    test('it follows the phone, and English stands in for the rest', () {
      phone(const [Locale('fr', 'CA')]);
      applyUiLang(null);
      expect(uiLocale.value, const Locale('fr'));
      expect(tr.settingsTitle, 'réglages');
      phone(const [Locale('ja')]);
      applyUiLang(null);
      expect(tr.settingsTitle, 'settings');
      // a chosen language is not the phone's business
      applyUiLang('de');
      expect(tr.settingsTitle, 'einstellungen');
    });

    test('a language not on offer is not used', () {
      enabledUiLangs = const ['en'];
      phone(const [Locale('es')]);
      applyUiLang('fr');
      expect(tr.settingsTitle, 'settings');
    });

    test('it is kept, apart from the word language', () async {
      appState.setUiLang('es');
      final again = AppState();
      await again.load();
      expect(again.uiLang, 'es');
      expect(again.lang, appState.lang);
      expect(tr.settingsTitle, 'ajustes');
      appState.setUiLang(null);
      final third = AppState();
      await third.load();
      expect(third.uiLang, isNull);
    });

    test('it goes into a backup and comes back', () async {
      for (final code in ['de', null]) {
        appState.setUiLang(code);
        final b = parseBackup(backupToText(appState));
        appState.setUiLang('fr');
        appState.restore(
          settings: b.settings,
          stats: b.stats,
          ach: b.achievements,
        );
        expect(appState.uiLang, code);
        final again = AppState();
        await again.load();
        expect(again.uiLang, code);
      }
    });

    test('a backup without it leaves it, a damaged one is refused', () {
      appState.setUiLang('es');
      appState.restore(settings: {}, stats: Stats(), ach: {});
      expect(appState.uiLang, 'es');
      expect(
        () => parseBackup(
          jsonEncode({
            'app': 'lexodle',
            'version': backupVersion,
            'settings': {'uiLang': 3},
          }),
        ),
        throwsFormatException,
      );
    });
  });

  group('the settings page', () {
    setUpAll(loadAppFonts);

    void screen(WidgetTester tester, Size size) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      appState.stats.played = 500;
    }

    testWidgets('no language row with only one language', (tester) async {
      enabledUiLangs = const ['en'];
      screen(tester, const Size(360, 5000));
      await tester.pumpWidget(const LexodleApp(initialRoute: '/settings'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('settings-language')), findsNothing);
      expect(find.byKey(const ValueKey('uilang-phone')), findsNothing);
    });

    testWidgets('choosing a language redraws the app and keeps the screens', (
      tester,
    ) async {
      screen(tester, const Size(360, 5000));
      await tester.pumpWidget(const LexodleApp(initialRoute: '/'));
      await tester.pumpAndSettle();
      appNavigatorKey.currentState!.pushNamed('/settings');
      await tester.pumpAndSettle();
      final state = tester.state(find.byType(SettingsPage));
      await tester.tap(find.byKey(const ValueKey('settings-language')));
      await tester.pumpAndSettle();
      expect(find.text('language'), findsOneWidget);
      expect(find.text('español'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('uilang-fr')));
      await tester.tap(find.byKey(const ValueKey('uilang-fr')));
      await tester.pumpAndSettle();
      expect(find.text('réglages'), findsOneWidget);
      expect(tester.state(find.byType(SettingsPage)), same(state));
      expect(appNavigatorKey.currentState!.canPop(), isTrue);
    });

    testWidgets("the phone's language changing while open is followed", (
      tester,
    ) async {
      screen(tester, const Size(360, 5000));
      phone(const [Locale('en')]);
      await tester.pumpWidget(const LexodleApp(initialRoute: '/settings'));
      await tester.pumpAndSettle();
      // the title is outside everything that listens to the app's state
      expect(find.text('settings'), findsOneWidget);
      phone(const [Locale('de', 'AT')]);
      await tester.pumpAndSettle();
      expect(find.text('einstellungen'), findsOneWidget);
    });

    for (final code in uiLangNames.keys) {
      testWidgets('it fits 360 dp at large text in $code', (tester) async {
        screen(tester, const Size(360, 6000));
        appState
          ..textSize = 3
          ..setUiLang(code);
        addTearDown(() => appState.textSize = 1);
        final before = BackupIO.current;
        BackupIO.current = _PickedBackup(backupToText(appState));
        addTearDown(() => BackupIO.current = before);
        await tester.pumpWidget(const LexodleApp(initialRoute: '/settings'));
        await tester.pumpAndSettle();
        expect(find.text(tr.settingsTitle), findsOneWidget);
        // no choice of a segmented track wraps out of its 42 high box
        void oneLine(List<String> labels) {
          for (final label in labels) {
            for (final e in find.text(label).evaluate()) {
              final p = e.renderObject! as RenderParagraph;
              final lines = p
                  .getBoxesForSelection(
                    TextSelection(baseOffset: 0, extentOffset: label.length),
                  )
                  .map((b) => b.top)
                  .toSet();
              expect(lines, hasLength(1), reason: '$code: "$label" wraps');
            }
          }
        }

        oneLine([
          tr.settingsThemeLight,
          tr.settingsThemeDark,
          tr.settingsThemeBlack,
          tr.settingsThemeSystem,
          tr.settingsTextSmall,
          tr.settingsTextNormal,
          tr.settingsTextLarge,
          tr.settingsTextHuge,
          tr.settingsContrastSub,
          tr.settingsVibrateSub,
          tr.settingsSoundSub,
          tr.settingsBackupSub,
          tr.settingsLogSub,
          tr.settingsSupportSub,
        ]);
        for (final popup in ['settings-language', 'settings-row-squish']) {
          final row = find.byKey(ValueKey(popup));
          await tester.ensureVisible(row);
          await tester.tap(row);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: popup);
          oneLine([
            tr.settingsAppLanguagePhone,
            tr.settingsLangOneSub,
            tr.settingsSwitcherSub,
            tr.settingsSquishLede,
            ...uiLangNames.values,
          ]);
          await tester.tap(find.byKey(const ValueKey('popup-close')));
          await tester.pumpAndSettle();
        }
        final backup = find.byKey(const ValueKey('settings-row-backup'));
        await tester.ensureVisible(backup);
        await tester.tap(backup);
        await tester.pumpAndSettle();
        // the summary of a backup about to be restored is the longest text
        await tester.tap(find.byKey(const ValueKey('backup-upload')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('backup-summary')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
