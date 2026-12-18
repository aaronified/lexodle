import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({'seenHowTo': true}));

  Future<void> open(WidgetTester tester, String lang) async {
    late WordBank bank;
    await tester.runAsync(() async {
      final langs = await WordBank.languages();
      bank = await WordBank.load(langs.firstWhere((l) => l.code == lang));
    });
    await tester.binding.setSurfaceSize(const Size(420, 1900));
    await appState.load();
    appState.setup(lang: lang, length: 5);
    await tester.pumpWidget(
      MaterialApp(
        home: GamePage(bank: bank),
        onGenerateRoute: onGenerateRoute,
      ),
    );
    await tester.pump();
  }

  /// A key down as a browser gives it: [ch] is what the key types.
  Future<void> key(WidgetTester tester, String ch) async {
    final focus = tester.widget<Focus>(
      find
          .descendant(of: find.byType(GamePage), matching: find.byType(Focus))
          .evaluate()
          .map((e) => e.widget)
          .whereType<Focus>()
          .firstWhere((f) => f.onKeyEvent != null)
          .let(find.byWidget),
    );
    focus.onKeyEvent!(
      focus.focusNode!,
      KeyDownEvent(
        physicalKey: PhysicalKeyboardKey.digit2,
        logicalKey: LogicalKeyboardKey(ch.runes.first),
        character: ch,
        timeStamp: Duration.zero,
      ),
    );
    await tester.pump();
  }

  List<String> slots(WidgetTester tester) =>
      (tester.state(find.byType(GamePage)) as dynamic).input.slots
          as List<String>;

  testWidgets('a key that types é types é in french (#339)', (tester) async {
    // a browser's key down carries the letter the layout makes (azerty's 2,
    // or a dead accent then e): it reaches the row like any other letter
    await open(tester, 'fr');
    await key(tester, 'é');
    await key(tester, 'É');
    expect(slots(tester).take(2), ['é', 'é']);
  });
}

extension<T> on T {
  R let<R>(R Function(T) f) => f(this);
}
