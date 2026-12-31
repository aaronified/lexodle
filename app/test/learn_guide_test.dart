import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/learn_guide.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await appState.load();
    // the guides and drills open at the 'learn' step: a veteran has it
    appState.lex.veteran = true;
  });

  test('blind and liar have a guide, no other mode, and no other game is '
      'named', () {
    for (final m in GameMode.values) {
      final g = modeGuide(m);
      if (m != GameMode.blind && m != GameMode.liar) {
        expect(g, isEmpty, reason: '$m');
        continue;
      }
      expect(g, isNotEmpty, reason: '$m');
      final text = [
        for (final sec in g) '${sec.heading} ${sec.lines.join(' ')}',
      ].join(' ').toLowerCase();
      for (final sec in g) {
        for (final l in sec.lines) {
          expect(l.length, lessThan(70), reason: '$m: $l');
        }
      }
      for (final name in ['wordle', 'nerdle', 'absurdle', 'sudoku']) {
        expect(text, isNot(contains(name)), reason: '$m');
      }
    }
  });

  testWidgets('a section of the blind guide opens alone', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1100));
    await tester.pumpWidget(
      const MaterialApp(home: ModeGuidePage(mode: GameMode.blind, section: 1)),
    );
    await tester.pump();
    expect(find.text('comparing guesses'), findsOneWidget);
    expect(find.text('what a count says'), findsNothing);
    expect(find.text('pencil'), findsNothing);
  });
}
