import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/end_word_row.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/save_word_button.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _en = Language('en', 'English', 'English', [5]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
  });

  /// The rows of a quartet or relay end sheet, in a panel 380 wide.
  Future<ColorScheme> pump(WidgetTester tester, List<EndWordRow> rows) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 380,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: rows,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return Theme.of(tester.element(find.byType(Column).first)).colorScheme;
  }

  Color wordColor(WidgetTester tester, String word) {
    final text = tester.widget<Text>(find.byKey(ValueKey('end-word-$word')));
    final spans = (text.textSpan! as TextSpan).children!;
    return (spans.last as TextSpan).style!.color!;
  }

  testWidgets('quartet rows: full width, named by board, green and red', (
    tester,
  ) async {
    final c = await pump(tester, [
      for (final (i, w) in ['water', 'light', 'found', 'mound'].indexed)
        EndWordRow(
          word: w,
          language: _en,
          prefix: 'board ${i + 1} · ',
          solved: w != 'mound',
          saveable: true,
        ),
    ]);
    expect(find.text('board 1 · water'), findsOneWidget);
    expect(find.text('board 4 · mound'), findsOneWidget);
    // each row, and its buttons, take the panel's full width: the chevron
    // ends at the right edge, the bookmark just before it
    for (final w in ['water', 'mound']) {
      final row = tester.getRect(
        find.byType(EndWordRow).at(w == 'water' ? 0 : 3),
      );
      expect(row.width, 380);
      final chevron = tester.getRect(find.byKey(ValueKey('end-word-open-$w')));
      expect(chevron.right, 380);
    }
    expect(find.byType(SaveWordButton), findsNWidgets(4));
    expect(
      tester.getRect(find.byType(SaveWordButton).first).right,
      tester.getRect(find.byKey(const ValueKey('end-word-open-water'))).left,
    );
    expect(wordColor(tester, 'water'), c.secondary);
    expect(wordColor(tester, 'mound'), c.error);
  });

  testWidgets('relay rows: named by word, a missed word red, no bookmark '
      'before the step of my words', (tester) async {
    final c = await pump(tester, [
      for (final (i, w) in ['crane', 'water', 'light', 'mound'].indexed)
        EndWordRow(
          word: w,
          language: _en,
          prefix: 'word ${i + 1} · ',
          solved: i < 3,
        ),
    ]);
    expect(find.text('word 2 · water'), findsOneWidget);
    expect(find.text('word 4 · mound'), findsOneWidget);
    expect(find.byType(SaveWordButton), findsNothing);
    expect(
      tester.getRect(find.byKey(const ValueKey('end-word-open-light'))).right,
      380,
    );
    expect(wordColor(tester, 'light'), c.secondary);
    expect(wordColor(tester, 'mound'), c.error);
  });
}
