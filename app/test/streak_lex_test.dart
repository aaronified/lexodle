import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/backup.dart';
import 'package:lexodle/lex.dart';
import 'package:lexodle/lex_widgets.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Streak lex a full balance could not pay is paid by the next games that
/// raise the streak.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Achievement streak(int level) =>
      achievementById('daily_streak')!.atLevel(level);

  GameResult daily(int days, {bool won = true, bool hinted = false}) =>
      GameResult(
        lang: 'en',
        length: 5,
        tries: 6,
        used: 3,
        won: won,
        daily: true,
        dailyStreak: days,
        hints: hinted ? const [HintKind.grey] : const [],
      );

  GameResult free({bool won = true, String lang = 'en'}) =>
      GameResult(lang: lang, length: 5, tries: 6, used: 3, won: won);

  int play(
    Lex l,
    GameResult r,
    String day, [
    List<Achievement> earned = const [],
  ]) => l.earn(
    earned,
    lang: r.lang,
    today: day,
    hinted: r.hinted,
    moved: (a, mark) => streakMove(a, r, mark),
    mark: r.dailyStreak,
  );

  /// A balance with [room] left, and the 3 day streak (worth 5) reached.
  Lex owing(int room) {
    final l = Lex()..balance = lexMaxBalance - room;
    play(l, daily(3), 'd3', [streak(0)]);
    return l;
  }

  final value = lexValue(streak(0));

  test('what does not fit is paid by the next days of the streak', () {
    final l = owing(0);
    expect(l.owed('en', 'daily_streak'), value);
    l.balance -= 2;
    expect(play(l, daily(4), 'd4'), 2); // part of it
    expect(l.owed('en', 'daily_streak'), value - 2);
    expect(l.lastCarried.single, (id: 'daily_streak', level: 0, lex: 2));
    expect(l.ledger.last.why, 'carry:daily_streak:0');
    l.balance -= 100;
    expect(play(l, daily(5), 'd5'), value - 2);
    expect(l.owed('en', 'daily_streak'), 0);
    expect(play(l, daily(6), 'd6'), 0);
  });

  test('a broken streak loses it', () {
    for (final broke in [daily(0, won: false), daily(1)]) {
      final l = owing(0)..balance = 0;
      expect(play(l, broke, 'd9'), 0);
      expect(l.owed('en', 'daily_streak'), 0);
    }
  });

  test('a run longer than the daily log keeps is still paid', () {
    final l = Lex()..balance = lexMaxBalance;
    play(l, daily(401), 'd1', [streak(3)]);
    l.balance = 0;
    expect(play(l, daily(401), 'd2'), lexValue(streak(3)));
  });

  test('other games and languages leave it alone', () {
    final l = owing(0)..balance = 0;
    expect(play(l, free(won: false), 'd4'), 0);
    expect(
      play(
        l,
        const GameResult(
          lang: 'fr',
          length: 5,
          tries: 6,
          used: 3,
          won: false,
          daily: true,
        ),
        'd4',
      ),
      0,
    );
    expect(l.owed('en', 'daily_streak'), value);
  });

  test('a hinted game pays nothing and keeps it', () {
    final l = owing(0)..balance = 0;
    expect(play(l, daily(4, hinted: true), 'd4'), 0);
    expect(l.owed('en', 'daily_streak'), value);
    expect(play(l, daily(5), 'd5'), value);
  });

  test('the next payout of the same achievement replaces it', () {
    final l = owing(0)..balance = lexMaxBalance - 1;
    final next = lexValue(streak(1));
    expect(play(l, daily(14), 'd14', [streak(1)]), 1);
    expect(l.owed('en', 'daily_streak'), next - 1);
    expect(l.lastCarried, isEmpty);
  });

  test('a win streak is paid by the next win, until a loss', () {
    final a = achievementById('quartet_win_streak')!.atLevel(0);
    const win = GameResult(
      lang: 'en',
      length: 5,
      tries: 9,
      used: 6,
      won: true,
      mode: GameMode.quartet,
    );
    const loss = GameResult(
      lang: 'en',
      length: 5,
      tries: 9,
      used: 9,
      won: false,
      mode: GameMode.quartet,
    );
    final l = Lex()..balance = lexMaxBalance;
    play(l, win, 'd1', [a]);
    l.balance -= 100;
    // the same day: it is part of the day's sum
    expect(play(l, win, 'd1'), lexValue(a));
    play(l, win, 'd1', [a]);
    expect(l.lastToday[a.id], lexValue(a));
    l.balance = lexMaxBalance;
    play(l, win, 'd2', [a]);
    play(l, loss, 'd2');
    expect(l.owed('en', a.id), 0);
  });

  test('a hint breaks the hint-free run', () {
    final a = achievementById('hint_free')!.atLevel(0);
    final l = Lex()..balance = lexMaxBalance;
    play(l, daily(5), 'd1', [a]);
    play(l, daily(6, hinted: true), 'd2');
    expect(l.owed('en', 'hint_free'), 0);
  });

  test('what is not a streak is not carried', () {
    final l = Lex()..balance = lexMaxBalance;
    play(l, free(), 'd1', [achievementById('wins')!.atLevel(0)]);
    expect(l.owed('en', 'wins'), 0);
  });

  test('it survives a save and a backup', () async {
    final l = owing(0);
    final again = Lex.fromJson(jsonDecode(jsonEncode(l.toJson())));
    expect(again.owed('en', 'daily_streak'), value);
    final s = AppState();
    await s.load();
    s.lex = again;
    final p = parseBackup(backupToText(s));
    expect(p.lex!.owed('en', 'daily_streak'), value);
    final odd = Lex.fromJson({
      'owed': {
        'en|x': [-1, 0, 0],
        'en|y': 'no',
      },
    });
    expect(odd.owed('en', 'x') + odd.owed('en', 'y'), 0);
  });

  test('the state pays it on the next daily', () async {
    final s = AppState();
    await s.load();
    s.lex.balance = lexMaxBalance;
    final got = [for (var d = 1; d <= 3; d++) s.recordGame(daily(d))];
    expect(got.last.map((a) => a.id), contains('daily_streak'));
    expect(s.lex.owed('en', 'daily_streak'), value);
    s.lex.balance = 0;
    s.recordGame(daily(4));
    expect(s.lex.owed('en', 'daily_streak'), 0);
    final again = AppState();
    await again.load();
    expect(again.lexBalance, s.lexBalance);
    expect(again.lex.owed('en', 'daily_streak'), 0);
  });

  testWidgets('the end panel lists carried lex, with no medal', (t) async {
    appState.lex = Lex();
    appState.stats.played = 20;
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: EarnedFold(
            [],
            carried: [(id: 'daily_streak', level: 0, lex: 4)],
          ),
        ),
      ),
    );
    expect(find.byType(LexChip), findsOneWidget);
    expect(find.textContaining('carried over'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('earned-fold')));
    await t.pump();
    expect(find.byKey(const ValueKey('carried-daily_streak')), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
