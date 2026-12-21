import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/profile.dart';
import 'package:lexodle/profile_sheet.dart';
import 'package:lexodle/you_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('round trip', () {
    final p = Profile.fromJson(
      Profile(name: 'ann', icon: 'bolt', bg: 2).toJson(),
    );
    expect((p.name, p.icon, p.bg), ('ann', 'bolt', 2));
  });

  test('damage is tolerated', () {
    for (final j in <Object?>[
      null,
      5,
      'x',
      [],
      {'name': 3, 'icon': 1, 'bg': 'a'},
    ]) {
      final p = Profile.fromJson(j);
      expect((p.name, p.icon, p.bg), ('player', 'ghost', 0));
    }
    final p = Profile.fromJson({
      'name': 'abcdefghijklmnopqrstuvwxyz',
      'icon': 'nope',
      'bg': 9,
    });
    expect(p.name, 'abcdefghijklmnop');
    expect((p.icon, p.bg), ('ghost', 0));
  });

  testWidgets('the chip shows the name and the sheet changes the profile', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
    appState.setProfile(Profile());
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    await tester.pumpWidget(MaterialApp(home: const Scaffold(body: YouPage())));
    await tester.pump();
    expect(find.text('player'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('you-chip')));
    await tester.pumpAndSettle();
    expect(find.text('your name and avatar'), findsOneWidget);
    expect(find.text('your name and photo'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('profile-icon-flame')));
    await tester.tap(find.byKey(const ValueKey('profile-bg-3')));
    await tester.enterText(find.byKey(const ValueKey('profile-name')), 'zed ');
    await tester.pump();
    expect(appState.profile.icon, 'flame');
    expect(appState.profile.bg, 3);
    expect(appState.profile.name, 'zed ');
    await tester.tap(find.byTooltip('close'));
    await tester.pumpAndSettle();
    expect(find.text('zed '), findsOneWidget);
    final p = await SharedPreferences.getInstance();
    expect(p.getString('profile'), contains('flame'));
  });

  testWidgets('the name shows its count, pink at the cap', (tester) async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
    appState.setProfile(Profile());
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    await tester.pumpWidget(MaterialApp(home: const Scaffold(body: YouPage())));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('you-chip')));
    await tester.pumpAndSettle();
    final c = Theme.of(tester.element(find.byType(TextField))).colorScheme;
    Text count() =>
        tester.widget<Text>(find.byKey(const ValueKey('profile-name-count')));
    expect(count().data, '6/$profileNameMax');
    expect(count().style!.color, c.onSurfaceVariant);
    expect(count().style!.fontWeight, isNot(FontWeight.bold));
    await tester.enterText(
      find.byKey(const ValueKey('profile-name')),
      'midnight puzzler',
    );
    await tester.pump();
    expect(count().data, '16/16');
    expect(count().style!.color, c.primary);
    expect(count().style!.fontWeight, FontWeight.bold);
    // a 17th letter does not go in, and the count says why
    await tester.enterText(
      find.byKey(const ValueKey('profile-name')),
      'midnight puzzlers',
    );
    await tester.pump();
    expect(appState.profile.name, 'midnight puzzler');
    expect(count().data, '16/16');
  });

  testWidgets('every swatch has an edge, pink when chosen', (tester) async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
    appState.setProfile(Profile(bg: 2));
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    await tester.pumpWidget(MaterialApp(home: const Scaffold(body: YouPage())));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('you-chip')));
    await tester.pumpAndSettle();
    final c = Theme.of(tester.element(find.byType(TextField))).colorScheme;
    Color edge(int b) {
      final box = tester.widget<Container>(
        find
            .descendant(
              of: find.byKey(ValueKey('profile-bg-$b')),
              matching: find.byType(Container),
            )
            .last,
      );
      final border = (box.decoration! as BoxDecoration).border! as Border;
      return border.top.color;
    }

    // all four colours are still offered, the stone one with a visible edge
    for (var b = 0; b < profileColours; b++) {
      expect(edge(b), b == 2 ? c.primary : c.outline, reason: 'colour $b');
    }
    await tester.tap(find.byKey(const ValueKey('profile-bg-0')));
    await tester.pump();
    expect(edge(0), c.primary);
    expect(edge(2), c.outline);
  });

  test('the swatch edge and the count, by themselves', () {
    final c = ThemeData.light().colorScheme;
    expect(swatchBorder(c, true).top.color, c.primary);
    expect(swatchBorder(c, false).top.color, c.outline);
    expect((nameCounter(c, 3) as Text).data, '3/$profileNameMax');
  });
}
