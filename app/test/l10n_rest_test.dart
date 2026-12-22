// What the screen areas left over (#282) show in each interface language, on a
// narrow phone with large text: the playstyle lesson, the three word sequence,
// the openings of the settings, the you page and the download notification.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/download_keeper.dart';
import 'package:lexodle/hint_pick.dart';
import 'package:lexodle/l10n/tr.dart';
import 'package:lexodle/lex.dart' show HintKind;
import 'package:lexodle/main.dart';
import 'package:lexodle/playstyle.dart';
import 'package:lexodle/precomputed_section.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/sequence_page.dart';
import 'package:lexodle/styles_page.dart';
import 'package:lexodle/words.dart';
import 'package:lexodle/you_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late WordBank bank;

  setUpAll(() async {
    await loadAppFonts();
    bank = await WordBank.load(
      (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
    );
  });

  tearDown(() {
    enabledUiLangs = const ['en', 'es', 'fr', 'de'];
    appState.uiLang = null;
    applyUiLang(null);
  });

  Future<void> ready(String code) async {
    enabledUiLangs = uiLangNames.keys.toList();
    SharedPreferences.setMockInitialValues({
      'seenHowTo': true,
      'dailyIntroSeen': true,
    });
    await appState.load();
    appState.setup(lang: 'en', length: 4);
    appState.setUiLang(code);
  }

  Future<void> open(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        theme: buildTheme(Brightness.dark),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.35)),
          child: child!,
        ),
        home: page,
        onGenerateRoute: onGenerateRoute,
      ),
    );
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.takeException(), isNull);
  }

  Future<void> scroll(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -500));
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
    }
  }

  for (final code in uiLangNames.keys) {
    testWidgets('the playstyle lesson fits in $code', (tester) async {
      await ready(code);
      await open(tester, StylesPage(bank: bank));
      expect(find.text(Behaviour.maximiser.title), findsOneWidget);
      await scroll(tester);
    });

    testWidgets('the sequence page fits in $code', (tester) async {
      await ready(code);
      await open(
        tester,
        SequencePage(bank: bank, findBenchmark: (_) async => throw 'none'),
      );
      await scroll(tester);
    });

    testWidgets('the openings and the you page fit in $code', (tester) async {
      await ready(code);
      await open(
        tester,
        const Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.symmetric(horizontal: 19),
            child: PrecomputedSection(),
          ),
        ),
      );
      expect(find.text(tr.restOpeningsIntro), findsOneWidget);
      await open(tester, const Scaffold(body: YouPage()));
      expect(find.text(tr.restPlayer), findsOneWidget);
      expect(noHintText(HintKind.green), tr.restHintNothing);
    });

    testWidgets('the download notification is in $code', (tester) async {
      await ready(code);
      const channel = MethodChannel('io.github.aaronified.lexodle/keepalive');
      final args = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        if (call.method == 'start')
          args.add((call.arguments as Map)['channel']);
        return null;
      });
      DownloadKeeper.enabled = true;
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        await DownloadKeeper.run(tr.restDownloadingOpenings, () async {});
      } finally {
        debugDefaultTargetPlatformOverride = null;
        DownloadKeeper.enabled = false;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        );
      }
      expect(args, [tr.restDownloadsChannel]);
    });
  }
}
