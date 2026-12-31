// Everything the app shows is in one column in the middle of a wide window: a
// screen, a bar, a sheet, a dialog or a toast wider than the column fails here.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/page_column.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/ui.dart';
import 'package:lexodle/ui_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where [box] is seen in the window: its rectangle, less what the scrollers
/// and clips round it hide.
Rect _seen(RenderBox box) {
  var rect = box.localToGlobal(Offset.zero) & box.size;
  RenderObject child = box;
  for (var p = box.parent; p != null; child = p, p = p.parent) {
    final clip = p.describeApproximatePaintClip(child);
    if (clip != null && p is RenderBox) {
      rect = rect.intersect(
        MatrixUtils.transformRect(p.getTransformTo(null), clip),
      );
    }
  }
  return rect;
}

/// The widgets on show that reach outside the column of a [window] wide.
List<String> _outside(WidgetTester tester, double window) {
  final width = window < columnWidth ? window : columnWidth;
  final left = (window - width) / 2, right = left + width;
  final out = <String>[];
  for (final e in tester.allElements) {
    final w = e.widget;
    if (w is! Scaffold &&
        w is! Material &&
        w is! AppBar &&
        w is! FlatTabBar &&
        w is! RichText &&
        w is! InkResponse &&
        w is! TextField) {
      continue;
    }
    final box = e.renderObject;
    if (box is! RenderBox || !box.attached || !box.hasSize) continue;
    final r = _seen(box);
    if (r.isEmpty) continue;
    if (r.left < left - .5 || r.right > right + .5) {
      out.add('${w.runtimeType} from ${r.left} to ${r.right}');
    }
  }
  return out;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
    appState.setup(lang: 'en', length: 5, tries: 6);
    appState.newUi = true;
    // (a player who has every tab, mode and row)
    appState.lex.veteran = true;
  });

  Future<void> open(WidgetTester tester, Size window, [String? route]) async {
    tester.view.physicalSize = window;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(LexodleApp(initialRoute: route));
    // the word file is read with real file IO, which fake-async cannot await
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future.delayed(const Duration(milliseconds: 150)),
      );
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  const desktop = Size(1280, 900);

  for (final route in [
    Routes.home,
    Routes.play,
    Routes.daily,
    Routes.solver,
    Routes.diy,
    Routes.learn,
    Routes.learnFree,
    Routes.learnChoose,
    Routes.learnGuide,
    Routes.learnStyles,
    Routes.howTo,
    Routes.words,
    Routes.about,
    Routes.settings,
    Routes.gameModes,
    Routes.modeSettings,
    Routes.history,
    Routes.achievements,
    Routes.playstyle,
    Routes.tiles,
    Routes.reminders,
    Routes.versus,
    Routes.firstGame,
    '${Routes.friend}?id=x',
  ]) {
    testWidgets('$route is in the column of a wide window', (tester) async {
      await open(tester, desktop, route);
      expect(find.byType(PageColumn), findsWidgets);
      expect(_outside(tester, desktop.width), isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the tabs and their bar are in the column', (tester) async {
    await open(tester, desktop);
    final bar = tester.getRect(find.byType(FlatTabBar));
    expect(bar.left, (desktop.width - columnWidth) / 2);
    expect(bar.width, columnWidth);
    for (final id in ['words', 'learn', 'you', 'today']) {
      await tester.tap(find.byKey(ValueKey('tab-$id-button')));
      await tester.pump(const Duration(seconds: 1));
      expect(_outside(tester, desktop.width), isEmpty, reason: id);
    }
  });

  for (final route in [Routes.leaderboard, Routes.friends]) {
    testWidgets('$route is in the column of a wide window', (tester) async {
      await open(tester, desktop);
      appNavigatorKey.currentState!.pushNamed(route);
      await tester.pumpAndSettle();
      expect(_outside(tester, desktop.width), isEmpty);
    });
  }

  for (final mode in GameMode.standard) {
    testWidgets('a game of ${mode.name} is in the column', (tester) async {
      appState.setup(mode: mode);
      await open(tester, desktop, Routes.play);
      expect(_outside(tester, desktop.width), isEmpty);
      appState.setup(mode: GameMode.classic);
    });
  }

  testWidgets('sheets, dialogs and toasts are too', (tester) async {
    await open(tester, desktop, Routes.play);
    final page = tester.element(find.byType(AppBar).last);
    showAppSheet<void>(
      page,
      builder: (_) => const SheetFrame(title: 'a sheet', child: Text('in it')),
    );
    await tester.pumpAndSettle();
    expect(find.text('in it'), findsOneWidget);
    expect(_outside(tester, desktop.width), isEmpty);
    appNavigatorKey.currentState!.pop();
    await tester.pumpAndSettle();

    showDialog<void>(
      context: page,
      builder: (_) => const Dialog(
        child: SizedBox(width: 900, height: 200, child: Text('a dialog')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('a dialog'), findsOneWidget);
    expect(_outside(tester, desktop.width), isEmpty);
    appNavigatorKey.currentState!.pop();
    await tester.pumpAndSettle();

    showToast(page, 'a toast');
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('a toast'), findsOneWidget);
    expect(_outside(tester, desktop.width), isEmpty);
    await tester.pumpAndSettle(const Duration(seconds: 1));
  });

  for (final (name, size) in [
    ('a tablet', const Size(800, 1200)),
    ('a phone on its side', const Size(860, 412)),
  ]) {
    testWidgets('$name has the column too', (tester) async {
      for (final route in [Routes.home, Routes.play, Routes.settings]) {
        await open(tester, size, route);
        expect(_outside(tester, size.width), isEmpty, reason: route);
        expect(tester.takeException(), isNull, reason: route);
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  testWidgets('a phone is filled from side to side', (tester) async {
    const phone = Size(412, 860);
    for (final route in [Routes.home, Routes.play, Routes.settings]) {
      await open(tester, phone, route);
      final page = tester.getRect(find.byType(Scaffold).last);
      expect(page.left, 0, reason: route);
      expect(page.width, phone.width, reason: route);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a window made wider keeps the page as it was', (tester) async {
    await open(tester, const Size(412, 860), Routes.diy);
    final before = tester.state(find.byType(Scaffold).last);
    tester.view.physicalSize = desktop;
    await tester.pump();
    expect(tester.state(find.byType(Scaffold).last), same(before));
    expect(_outside(tester, desktop.width), isEmpty);
  });

  testWidgets('a notch at the side is taken from the margin first', (
    tester,
  ) async {
    late MediaQueryData inside;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(560, 400),
            padding: EdgeInsets.fromLTRB(50, 10, 0, 20),
          ),
          child: PageColumn(
            child: Builder(
              builder: (context) {
                inside = MediaQuery.of(context);
                return const SizedBox();
              },
            ),
          ),
        ),
      ),
    );
    expect(inside.size, const Size(columnWidth, 400));
    // 40 of the 50 are in the margin
    expect(inside.padding, const EdgeInsets.fromLTRB(10, 10, 0, 20));
  });

  test('every page of the app opens in the column', () {
    // a route of Flutter's own has no column: use AppPageRoute, or put the
    // page in a PageColumn
    final bare = RegExp(
      r'(?<!\w)(MaterialPageRoute|CupertinoPageRoute|PageRouteBuilder)(<\w+>)?\(',
    );
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final text = f.readAsStringSync();
      if (!bare.hasMatch(text)) continue;
      expect(text, contains('PageColumn('), reason: f.path);
    }
  });
}
