import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/first_run/lesson_game.dart';
import 'package:lexodle/first_run/mode_lesson_page.dart';
import 'package:lexodle/logic.dart' show Mark;
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/place_info.dart';
import 'package:lexodle/ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _lessonModes = [
  GameMode.quartet,
  GameMode.relay,
  GameMode.lockdown,
  GameMode.blind,
  GameMode.equations,
  GameMode.mastermind,
  GameMode.themed,
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
    appState.setup(lang: 'en', length: 5, tries: 6);
    appState.modesTaught.clear();
  });

  late LessonBank bank;
  var done = 0;

  Future<void> open(WidgetTester t, GameMode mode) async {
    await t.binding.setSurfaceSize(const Size(420, 1100));
    addTearDown(() => t.binding.setSurfaceSize(null));
    bank = (await t.runAsync(() => loadLessonBank(mode)))!;
    done = 0;
    await t.pumpWidget(
      MaterialApp(
        home: ModeLessonPage(mode: mode, onDone: () => done++),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await t.pump();
    }
  }

  Future<void> typeWord(
    WidgetTester t,
    String w, {
    Set<int> skip = const {},
  }) async {
    // the slots a lockdown locked are not typed
    for (var i = 0; i < w.length; i++) {
      if (skip.contains(i)) continue;
      await t.sendKeyEvent(LogicalKeyboardKey.keyA, character: w[i]);
    }
    await t.pump();
  }

  Future<void> enter(WidgetTester t) async {
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
  }

  String coach(WidgetTester t) =>
      (t.widget(find.byKey(const ValueKey('coach'))) as Text).data!;

  /// A scripted play: a mirror of the lesson works out which word to type next.
  String nextWord(LessonGame m, GameMode mode) {
    if (m.made == 0) return bank.engine.pool.first;
    switch (mode) {
      case GameMode.quartet:
        return m.targets[m.solved.indexOf(false)];
      case GameMode.relay:
        if (m.targets.length > m.active) return m.targets[m.active];
        return bank.engine.pool.firstWhere(
          (w) => !m.boards.any((b) => b.any((r) => r.word == w)),
        );
      case GameMode.mastermind:
        return m.candidates.first;
      default:
        return m.targets.first;
    }
  }

  Future<void> playToTheEnd(WidgetTester t, GameMode mode) async {
    final mirror = LessonGame(mode, bank.engine);
    var guard = 0;
    while (!mirror.done && guard++ < 60) {
      final w = nextWord(mirror, mode);
      await typeWord(t, w, skip: mirror.greens.keys.toSet());
      await enter(t);
      mirror.guess(w);
    }
    expect(mirror.done, isTrue);
  }

  for (final mode in _lessonModes) {
    testWidgets('${mode.label}: builds, plays to the end, finishes once', (
      t,
    ) async {
      await open(t, mode);
      expect(find.text('lesson'), findsOneWidget);
      expect(find.byKey(const ValueKey('lesson-close')), findsOneWidget);
      expect(coach(t), isNotEmpty);
      // no tries limit and no guess count anywhere
      expect(find.textContaining('tries'), findsNothing);
      expect(find.textContaining('left'), findsNothing);
      expect(appState.isTaught(mode), isFalse);

      await playToTheEnd(t, mode);
      expect(find.byKey(const ValueKey('lesson-got-it')), findsOneWidget);
      expect(done, 0);
      expect(appState.isTaught(mode), isFalse);

      await t.tap(find.byKey(const ValueKey('lesson-got-it')));
      await t.pump();
      expect(done, 1);
      expect(appState.isTaught(mode), isTrue);

      // the X after finishing does not call it again
      await t.tap(find.byKey(const ValueKey('lesson-close')));
      await t.pump();
      expect(done, 1);
    });
  }

  testWidgets('the X calls onDone once and does not mark the mode', (t) async {
    await open(t, GameMode.quartet);
    await t.tap(find.byKey(const ValueKey('lesson-close')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('lesson-close')));
    await t.pump();
    expect(done, 1);
    expect(appState.isTaught(GameMode.quartet), isFalse);
  });

  testWidgets('"got it" is offered after two guesses, and hides the tip', (
    t,
  ) async {
    await open(t, GameMode.mastermind);
    expect(find.byKey(const ValueKey('lesson-got-it')), findsNothing);
    final mirror = LessonGame(GameMode.mastermind, bank.engine);
    for (var i = 0; i < 2; i++) {
      final w = nextWord(mirror, GameMode.mastermind);
      await typeWord(t, w);
      await enter(t);
      mirror.guess(w);
    }
    expect(find.byKey(const ValueKey('lesson-got-it')), findsOneWidget);
    expect(
      (t.widget(find.byKey(const ValueKey('lesson-status'))) as Caption).text,
      '${mirror.candidates.length} possible words',
    );
    final tip = coach(t);
    await t.tap(find.byKey(const ValueKey('lesson-got-it')));
    await t.pump();
    // the lesson goes on: only the tip is gone
    expect(done, 0);
    expect(appState.isTaught(GameMode.mastermind), isTrue);
    expect(find.text(tip), findsNothing);
    expect(find.byKey(const ValueKey('lesson-got-it')), findsNothing);
    expect(find.text('lesson'), findsOneWidget);
  });

  testWidgets('lockdown: a bad word costs a heart and says so', (t) async {
    await open(t, GameMode.lockdown);
    expect(coach(t), startsWith('right places lock by themselves'));
    await typeWord(t, 'qqqqq');
    await enter(t);
    expect(coach(t), 'not in the word list. you lose a heart.');
    // the same word again costs nothing, and the line says so
    await enter(t);
    expect(coach(t), 'not in the word list.');
  });

  testWidgets('equations: a false equation is refused with its reason', (
    t,
  ) async {
    await open(t, GameMode.equations);
    await typeWord(t, '1+1+1=33');
    await enter(t);
    expect(coach(t), 'both sides must be equal');
  });

  testWidgets('blind: the counts show and a tap pencils a colour', (t) async {
    await open(t, GameMode.blind);
    await typeWord(t, bank.engine.pool.first);
    await enter(t);
    expect(find.byKey(const ValueKey('count-0-g')), findsOneWidget);
    // row 1 is 0 · 0: every tile is settled, with the dot, at once
    expect(find.byKey(const ValueKey('helper-dot')), findsNWidgets(6));
    expect(coach(t), startsWith('a dot is worked out for you'));
  });

  Future<void> tapTile(WidgetTester t, int r, int i, [int times = 1]) async {
    for (var k = 0; k < times; k++) {
      await t.tap(find.byKey(ValueKey('tile-$r-$i')));
      await t.pump();
    }
  }

  Finder example() => find.byKey(const ValueKey('coach-example'));

  testWidgets('blind: the coach explains each dot as the board shows it', (
    t,
  ) async {
    await open(t, GameMode.blind);
    await typeWord(t, 'crane');
    await enter(t);
    // five settled tiles, and the sixth dot is the example under the line
    expect(find.byKey(const ValueKey('helper-dot')), findsNWidgets(6));
    expect(
      coach(t),
      'a dot is worked out for you, for convenience. only basic sums are '
      'done, so not every tile gets one. a black dot: settled by the counts. '
      '0 right, 0 elsewhere, so c, r, a, n and e are out.',
    );
    final ex = t.widget<MarkTile>(example());
    expect((ex.ch, ex.mark, ex.helper), ('e', Mark.absent, true));

    await typeWord(t, 'house');
    await enter(t);
    expect(
      coach(t),
      'e is out by guess 1, so it is grey here too, with the black dot. '
      'the plain tiles are yours: tap one to pencil a colour.',
    );
    expect(example(), findsNothing);

    // the h of house pencilled grey (grey, yellow, green): no dot yet
    await tapTile(t, 1, 0);
    expect(find.byKey(const ValueKey('seen-dot')), findsNothing);
    await typeWord(t, 'ghost');
    await enter(t);
    // the h of ghost, and the example tile under the line
    expect(find.byKey(const ValueKey('seen-dot')), findsNWidgets(2));
    expect(
      coach(t),
      'a grey dot on a plain tile: you marked that letter grey elsewhere on '
      'this board. h is grey in guess 2.',
    );
    final grey = t.widget<MarkTile>(example());
    expect((grey.ch, grey.mark, grey.seen), ('h', null, Mark.absent));

    // the s of house: yellow, then green, each dot explained when it shows.
    // the taps go grey, yellow, green, so the yellow is explained on the way
    // to the green, and the green is the third colour: it carries the note
    await tapTile(t, 1, 3, 2);
    expect(
      coach(t),
      'a wrong-place dot: s is marked in the wrong place elsewhere on this '
      'board, in guess 2.',
    );
    await tapTile(t, 1, 3);
    expect(
      coach(t),
      'a right-place dot: s is marked in the right place elsewhere on this '
      'board, in guess 2. grey, wrong place or right place: as marked there.',
    );
    expect(t.widget<MarkTile>(example()).seen, Mark.correct);
  });

  testWidgets('blind: the settled dot is named white in the dark theme', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(420, 1100));
    addTearDown(() => t.binding.setSurfaceSize(null));
    bank = (await t.runAsync(() => loadLessonBank(GameMode.blind)))!;
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: Brightness.dark),
        home: ModeLessonPage(mode: GameMode.blind, onDone: () {}),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await t.pump();
    }
    await typeWord(t, 'crane');
    await enter(t);
    expect(coach(t), contains('a white dot: settled by the counts.'));
  });

  testWidgets('classic is the first game again', (t) async {
    await open(t, GameMode.classic);
    expect(find.text('practice'), findsOneWidget);
  });

  test('a taught mode is kept and is not taught twice', () async {
    expect(appState.isTaught(GameMode.relay), isFalse);
    appState.markTaught(GameMode.relay);
    appState.markTaught(GameMode.relay);
    expect(appState.isTaught(GameMode.relay), isTrue);
    expect(appState.isTaught(GameMode.blind), isFalse);
    final p = await SharedPreferences.getInstance();
    expect(p.getStringList('modesTaught'), ['relay']);
    // it comes back after a restart
    await appState.load();
    expect(appState.isTaught(GameMode.relay), isTrue);
    expect(appState.settingsJson()['modesTaught'], ['relay']);
  });

  testWidgets("themed: the info dot takes the game's touch area (#319)", (
    t,
  ) async {
    await open(t, GameMode.themed);
    await typeWord(t, bank.engine.pool.first);
    await enter(t);
    await t.pumpAndSettle();
    final dot = find.byKey(const ValueKey('place-dot-0'));
    final tile = t.getSize(find.byKey(const ValueKey('tile-0-0')));
    expect(t.getSize(dot), Size(placeArea, tile.height + 6));
  });

  testWidgets('relay: a waiting board keeps its caption readable (#307)', (
    t,
  ) async {
    await open(t, GameMode.relay);
    Caption caption(int i) =>
        t.widget<Caption>(find.byKey(ValueKey('board-caption-$i')));
    expect(caption(0).color, isNull);
    final c = Theme.of(t.element(find.byKey(const ValueKey('board-caption-3'))))
        .colorScheme;
    expect(caption(3).color, disabledArrowColor(c));
  });
}
