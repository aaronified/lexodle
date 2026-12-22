import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/lex.dart';
import 'package:lexodle/lex_widgets.dart';

// issue #424: the equations mode says digits and signs, not letters or words;
// the classic mode keeps its wording.
void main() {
  test('equations hint titles say digit or sign', () {
    expect(
      hintTitle(HintKind.yellow, equations: true),
      'a digit or sign that is in',
    );
    expect(
      hintTitle(HintKind.green, equations: true),
      'a digit or sign in its place',
    );
    expect(hintTitle(HintKind.grey, equations: true), 'rule one out');
  });

  test('equations hint descriptions say digit or sign', () {
    expect(
      hintDoes(HintKind.grey, equations: true),
      'a digit or sign that is not in it',
    );
    expect(
      hintDoes(HintKind.yellow, equations: true),
      'a digit or sign that is in it',
    );
    expect(
      hintDoes(HintKind.green, equations: true),
      'a digit or sign and where it goes',
    );
  });

  test('classic hint wording is unchanged', () {
    expect(hintTitle(HintKind.grey), 'rule one out');
    expect(hintTitle(HintKind.yellow), 'a letter that is in');
    expect(hintTitle(HintKind.green), 'a letter in its place');
    expect(hintDoes(HintKind.grey), 'a letter that is not in the word');
    expect(hintDoes(HintKind.yellow), 'a letter that is in the word');
    expect(hintDoes(HintKind.green), 'a letter and where it goes');
    expect(
      hintTitle(HintKind.yellow, equations: false),
      hintTitle(HintKind.yellow),
    );
    expect(
      hintDoes(HintKind.green, equations: false),
      hintDoes(HintKind.green),
    );
  });
}
