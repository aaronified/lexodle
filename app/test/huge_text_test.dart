// The app's largest text size in German and Hungarian, on small and usual
// phones: no word broken in the middle, nothing over its neighbour, nothing
// cut off.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/achievements_page.dart';
import 'package:lexodle/choose_dailies_sheet.dart';
import 'package:lexodle/diy.dart';
import 'package:lexodle/diy_controls.dart';
import 'package:lexodle/history_page.dart';
import 'package:lexodle/l10n/tr.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/mode_settings_page.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/sheet_language.dart';
import 'package:lexodle/store.dart';
import 'package:lexodle/ui.dart';
import 'package:lexodle/today_prefs.dart';
import 'package:lexodle/ui_kit.dart';
import 'package:lexodle/words.dart';
import 'package:lexodle/words_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fonts.dart';

const sizes = [Size(360, 640), Size(411, 914)];

/// Every word under [of] that is drawn over two lines.
List<String> brokenWords(WidgetTester tester, Finder of) {
  final letter = RegExp(r'\p{L}', unicode: true);
  final broken = <String>[];
  void visit(RenderObject o) {
    if (o is RenderParagraph) {
      final text = o.text.toPlainText();
      List<TextBox> at(int i) => o.getBoxesForSelection(
        TextSelection(baseOffset: i, extentOffset: i + 1),
      );
      for (var i = 1; i < text.length; i++) {
        if (!letter.hasMatch(text[i - 1]) || !letter.hasMatch(text[i])) {
          continue;
        }
        final a = at(i - 1), b = at(i);
        if (a.isNotEmpty && b.isNotEmpty && b.first.top > a.first.top + 4) {
          broken.add('$text @$i');
        }
      }
    }
    o.visitChildren(visit);
  }

  visit(tester.renderObject(of));
  return broken;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  setUp(() async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
    appState.lex.veteran = true;
    sheetLanguage.reset();
  });

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> show(
    WidgetTester tester,
    String lang,
    Size size,
    Widget home,
  ) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      for (final l in await WordBank.languages()) {
        if (l.code == lang || l.code == 'en') await WordBank.load(l);
      }
    });
    appState.lang = lang;
    applyUiLang(lang);
    addTearDown(() => applyUiLang('en'));
    sheetLanguage.select(lang);
    final scale = AppState.textScales.last;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        locale: Locale(lang),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        onGenerateRoute: onGenerateRoute,
        builder: (context, child) => MediaQuery.withClampedTextScaling(
          minScaleFactor: scale,
          maxScaleFactor: scale,
          child: child!,
        ),
        home: home,
      ),
    );
    await settle(tester);
  }

  void cases(
    String name,
    Future<void> Function(WidgetTester, String, Size) body,
  ) {
    for (final lang in ['de', 'hu']) {
      for (final size in sizes) {
        testWidgets(
          '$name, $lang, ${size.width.toInt()} wide',
          (tester) => body(tester, lang, size),
        );
      }
    }
  }

  cases('mode settings break no word', (tester, lang, size) async {
    appState.setup(mode: GameMode.quartet);
    await show(tester, lang, size, const ModeSettingsPage());
    expect(brokenWords(tester, find.byType(ModeSettingsPage)), isEmpty);
  });

  cases('game modes break no word', (tester, lang, size) async {
    appState.setup(mode: GameMode.quartet);
    await show(tester, lang, size, const Scaffold(body: SizedBox()));
    Navigator.of(tester.element(find.byType(Scaffold)))
        .pushNamed(Routes.gameModes);
    await settle(tester);
    expect(
      brokenWords(tester, find.byKey(const ValueKey('game-modes-list'))),
      isEmpty,
    );
  });

  cases('diy choosers overlap no neighbour', (tester, lang, size) async {
    await show(tester, lang, size, const DiyPage());
    // the value on show in each chooser is narrower than the room between its
    // chevrons, so it cannot reach into the value beside it
    for (final chooser in find.byType(SwipeChoice<dynamic>).evaluate()) {
      final of = find.byWidget(chooser.widget);
      final widget = chooser.widget as SwipeChoice<dynamic>;
      final label = widget.items.firstWhere((i) => i.$1 == widget.selected).$2;
      final text = find.descendant(of: of, matching: find.text(label));
      expect(
        tester.renderObject<RenderBox>(text).size.width *
            tester.renderObject<RenderBox>(text).getTransformTo(null).row0.x,
        lessThanOrEqualTo(tester.getSize(of).width - 76),
        reason: label,
      );
      // and nothing is shrunk to get there
      expect(
        tester.renderObject<RenderBox>(text).getTransformTo(null).row0.x,
        closeTo(1, .01),
        reason: label,
      );
    }
  });

  cases('history stats break no word', (tester, lang, size) async {
    await show(tester, lang, size, HistoryPage());
    expect(brokenWords(tester, find.byKey(const ValueKey('overall'))), isEmpty);
  });

  cases('achievement stats break no word', (tester, lang, size) async {
    await show(tester, lang, size, const AchievementsPage());
    expect(brokenWords(tester, find.byType(StatsStrip)), isEmpty);
  });

  cases('the dailies sort shrinks no choice', (tester, lang, size) async {
    await show(
      tester,
      lang,
      size,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showChooseDailies(context),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await settle(tester);
    final labels = find.descendant(
      of: find.byKey(const ValueKey('sort')),
      matching: find.byType(Text),
    );
    expect(labels, findsNWidgets(TodaySort.values.length));
    for (final e in labels.evaluate()) {
      final box = e.renderObject! as RenderBox;
      expect(
        box.getTransformTo(null).row0.x,
        closeTo(1, .01),
        reason: (e.widget as Text).data,
      );
    }
  });

  cases('both word tabs are whole', (tester, lang, size) async {
    await show(tester, lang, size, const Scaffold(body: WordsPage()));
    final collected = find.byKey(const ValueKey('words-tab-collected'));
    await tester.tap(collected);
    await settle(tester);
    for (final tab in ['saved', 'collected']) {
      final rect = tester.getRect(find.byKey(ValueKey('words-tab-$tab')));
      expect(rect.left, greaterThanOrEqualTo(0), reason: tab);
      expect(rect.right, lessThanOrEqualTo(size.width), reason: tab);
    }
    // and they start at the page's margin, one over the other or side by side
    expect(
      tester.getRect(find.byKey(const ValueKey('words-tab-saved'))).left,
      pageMargin,
    );
  });

  cases('the diy title is whole', (tester, lang, size) async {
    // pushed over a page, as the app opens it, so it has its back arrow
    await show(tester, lang, size, const Scaffold(body: SizedBox()));
    Navigator.of(tester.element(find.byType(Scaffold)))
        .push(MaterialPageRoute<void>(builder: (_) => const DiyPage()));
    await settle(tester);
    final title = find.descendant(
      of: find.byType(AppBar),
      matching: find.text(tr.gameDiyTitle),
    );
    final drawn = tester.renderObject<RenderParagraph>(title);
    expect(drawn.didExceedMaxLines, isFalse);
    final needed = TextPainter(
      text: drawn.text,
      textDirection: TextDirection.ltr,
      textScaler: drawn.textScaler,
      maxLines: drawn.softWrap ? drawn.maxLines : 1,
    )..layout(maxWidth: drawn.size.width);
    expect(needed.didExceedMaxLines, isFalse, reason: tr.gameDiyTitle);
    expect(needed.width, lessThanOrEqualTo(drawn.size.width + .5));
    expect(brokenWords(tester, find.byType(AppBar)), isEmpty);
  });
}
