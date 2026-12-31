import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/after_dark.dart';
import 'package:lexodle/after_dark_sheet.dart';
import 'package:lexodle/difficulty.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/game_modes_dialog.dart';
import 'package:lexodle/google_account.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/l10n/tr.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/packs.dart';
import 'package:lexodle/players.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/settings_page.dart';
import 'package:lexodle/sync.dart';
import 'package:lexodle/today_page.dart';
import 'package:lexodle/versus_game.dart';
import 'package:lexodle/wiktionary.dart' show prefetchDefinitions;
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_sync_server.dart';
import 'support/fonts.dart';

class _Google extends GoogleAccount {
  /// What Google gives when it is asked for the age group; null: they said no.
  String? age = 'a-token';
  int asked = 0;
  @override
  Future<void> readyForAge() async {}
  @override
  Future<String?> ageToken(String? account, String email) async {
    asked++;
    return age;
  }

  @override
  Future<void> forget() async {}
  @override
  Future<Uint8List?> mark() async => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final server = FakeServer();
  final said = <String, Map<String, dynamic>>{};
  late _Google google;
  late AfterDark dark;
  late Language en;
  var adult = false; // what the server keeps
  var who = 0;

  void answer(String route, Object Function(Map<String, dynamic> b) a) =>
      server.others[route] = (b) => a(said[route] = b);

  setUpAll(() async {
    await loadAppFonts();
    Sync.clientFactory = server.client;
    en = (await WordBank.languages()).firstWhere((l) => l.code == 'en');
    await WordBank.load(en);
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    server
      ..accounts.clear()
      ..sessions.clear()
      ..others.clear();
    said.clear();
    adult = false;
    answer('GET /v1/adult', (_) => {'adult': adult});
    answer('POST /v1/adult', (_) => {'adult': adult = true});
    answer('DELETE /v1/adult', (_) => {'adult': adult = false});
    answer('GET /v1/player', (_) => {'id': 'me000000', 'named': true});
    answer('PUT /v1/player', (b) => {'id': 'me000000', ...b});
    answer('GET /v1/friends', (_) => const {});
    answer('GET /v1/versus', (_) => {'versus': const []});
    GoogleAccount.current = google = _Google();
    await appState.load();
    appState
      ..forgetProgress()
      ..history = History()
      ..setup(lang: 'en', length: 5, tries: 6, mode: GameMode.classic);
    appState.stats.played = 500;
    appState.lex.veteran = true;
    await players.start();
    await appSync.start();
    dark = afterDark;
    await startAfterDark();
    prefetchDefinitions = false;
  });

  tearDown(() async {
    await dark.switchOff();
    await appSync.signOut();
  });

  Future<void> signIn() => appSync.signIn(idToken('dark${++who}'));
  Future<void> open() async {
    await signIn();
    expect(await dark.check('t'), DarkAsked.on);
  }

  group('it is locked', () {
    test('until the server has checked, and only then', () async {
      expect(playableModes('en'), isNot(contains(GameMode.afterDark)));
      await signIn();
      expect(dark.open, isFalse);
      expect(await dark.known(), isFalse);
      expect(await dark.check('the token'), DarkAsked.on);
      expect(said['POST /v1/adult'], {'accessToken': 'the token'});
      expect(dark.open, isTrue);
      expect(playableModes('en'), contains(GameMode.afterDark));
      expect(playableModes('de'), isNot(contains(GameMode.afterDark)));
      // (and in nothing that lists dailies, achievements or lessons)
      expect(GameMode.loopFor('en'), isNot(contains(GameMode.afterDark)));
      expect(GameMode.standard, isNot(contains(GameMode.afterDark)));
      expect(GameMode.standard.length, GameMode.values.length - 1);
    });

    test('for who is not of age, or did not let Google say', () async {
      await signIn();
      answer('POST /v1/adult', (_) => {'adult': false});
      expect(await dark.check('t'), DarkAsked.notAdult);
      for (final (code, status, asked) in [
        ('age_not_shared', 403, DarkAsked.notShared),
        ('other_account', 403, DarkAsked.otherAccount),
        ('age_not_set_up', 503, DarkAsked.failed),
        ('google', 502, DarkAsked.failed),
      ]) {
        answer('POST /v1/adult', (_) => throw (status, code));
        expect(await dark.check('t'), asked);
        expect(dark.open, isFalse);
      }
      expect(appSync.account, isNotNull, reason: 'still signed in');
    });

    test('once signed out, and for another account', () async {
      await open();
      appState.setup(mode: GameMode.afterDark);
      expect(appState.mode, GameMode.afterDark);
      await appSync.signOut();
      expect(dark.open, isFalse);
      expect(appState.mode, GameMode.classic);
      await expectLater(afterDarkBank(en), throwsA(isA<PackClosed>()));
      adult = false;
      await signIn();
      expect(dark.open, isFalse);
    });

    test('again once it is switched off, also with no connection', () async {
      await open();
      server.offline = true;
      await dark.switchOff();
      expect(dark.open, isFalse);
      expect(adult, isTrue);
      // the server is told at the next start
      server.offline = false;
      final next = AfterDark(appSync);
      await next.start();
      await pumpEventQueue();
      expect(adult, isFalse);
      expect(next.open, isFalse);
      next.dispose();
    });

    test('when another device switched it off', () async {
      await open();
      final next = AfterDark(appSync);
      adult = false;
      await next.start();
      await pumpEventQueue();
      expect(next.open, isFalse);
      next.dispose();
    });
  });

  test('what is kept of it is an account, and no age or token', () async {
    await open();
    final kept = (await SharedPreferences.getInstance()).getString('afterDark');
    expect(jsonDecode(kept!), {'on': appSync.account});
  });

  test('a backup says nothing of it', () async {
    await open();
    appState.setup(mode: GameMode.afterDark, draw: Draw.equal);
    final text = jsonEncode(appState.settingsJson());
    expect(text, isNot(contains('afterDark')));
    expect(appState.settingsJson()['mode'], GameMode.classic.index);
  });

  test('its lengths: 4 letters are too few, and it says so', () async {
    await open();
    final counts = await packCounts(en, {WordPack.afterDark});
    expect(counts, afterDarkCounts);
    expect(afterDarkTooFew(4), tr.packTooFew(afterDarkCounts[4]!, '50'));
    for (final n in [5, 6, 7, 8]) {
      expect(afterDarkTooFew(n), isNull);
    }
  });

  group('in the settings', () {
    Future<void> show(WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 3600));
      await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
      await tester.pump();
    }

    final row = find.byKey(const ValueKey('after-dark-switch'));
    bool on(WidgetTester tester) => tester.widget<Switch>(row).value;

    testWidgets('one row asks Google, once it was said what for', (t) async {
      GoogleAccount.webClientId = 'an.apps.googleusercontent.com';
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      await t.runAsync(signIn);
      await show(t);
      expect(on(t), isFalse);
      await t.tap(row);
      await t.pumpAndSettle();
      expect(find.text(tr.darkAsk), findsOneWidget);
      expect(find.text(tr.darkHint), findsOneWidget);
      expect(google.asked, 0);
      // the player says no
      google.age = null;
      await t.tap(find.byKey(const ValueKey('dark-check')));
      await t.pumpAndSettle();
      expect(find.text(tr.darkNotShared), findsOneWidget);
      expect(said, isNot(contains('POST /v1/adult')));
      google.age = 'yes';
      await t.tap(find.byKey(const ValueKey('dark-check')));
      await t.pumpAndSettle();
      expect(find.text(tr.darkOn), findsOneWidget);
      expect(on(t), isTrue);
      await t.tap(row);
      await t.pumpAndSettle();
      expect(on(t), isFalse);
      expect(adult, isFalse);
      await t.pump(const Duration(seconds: 5));
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('a player checked on another device is not asked', (t) async {
      await t.runAsync(signIn);
      adult = true;
      late BuildContext at;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                at = context;
                return const SizedBox();
              },
            ),
          ),
        ),
      );
      await switchAfterDark(at, on: true);
      await t.pump();
      expect(dark.open, isTrue);
      expect(google.asked, 0);
      await t.pump(const Duration(seconds: 5));
    });
  });

  group('a length with too few answers', () {
    testWidgets('greys play on the today tab, and says why', (t) async {
      await t.runAsync(open);
      await t.binding.setSurfaceSize(const Size(420, 900));
      appState.setup(mode: GameMode.afterDark, length: 4);
      await t.pumpWidget(
        const MaterialApp(
          onGenerateRoute: onGenerateRoute,
          home: Scaffold(body: TodayPage()),
        ),
      );
      await t.pump();
      FilledButton play() =>
          t.widget(find.byKey(const ValueKey('free-play-start')));
      final why = find.byKey(const ValueKey('free-play-too-few'));
      expect(play().onPressed, isNull);
      expect(
        find.descendant(
          of: why,
          matching: find.textContaining(afterDarkTooFew(4)!),
        ),
        findsOneWidget,
      );
      appState.setup(length: 5);
      await t.pump();
      expect(play().onPressed, isNotNull);
      expect(why, findsNothing);
      // (another mode has words enough of 4 letters)
      appState.setup(length: 4, mode: GameMode.classic);
      await t.pump();
      expect(play().onPressed, isNotNull);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('greys play in the game modes, and can be chosen', (t) async {
      await t.runAsync(open);
      await t.binding.setSurfaceSize(const Size(360, 640));
      appState.setup(mode: GameMode.afterDark, length: 5);
      await t.pumpWidget(const MaterialApp(home: GameModesDialog()));
      await t.pump();
      FilledButton play() =>
          t.widget(find.byKey(const ValueKey('settings-play')));
      String line() => t
          .widget<Text>(find.byKey(const ValueKey('difficulty-summary')))
          .data!;
      expect(play().onPressed, isNotNull);
      expect(line(), contains('${afterDarkCounts[5]}'));
      expect(t.takeException(), isNull);
      t.widget<DifficultyMatrix>(find.byType(DifficultyMatrix)).onChanged(6, 4);
      await t.pump();
      expect(play().onPressed, isNull);
      expect(line(), contains(afterDarkTooFew(4)!));
      expect(t.takeException(), isNull);
    });
  });

  group('a game of it', () {
    Future<(WordBank, String)> bankAndWord() async {
      final bank = await afterDarkBank(en);
      return (bank, bank.answers(5).first);
    }

    Future<void> type(WidgetTester t, String word) async {
      for (final l in word.split('')) {
        await t.sendKeyEvent(LogicalKeyboardKey(l.codeUnitAt(0)));
      }
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pump(const Duration(seconds: 3));
    }

    testWidgets('leaves nothing behind', (t) async {
      final (bank, _) = (await t.runAsync(() async {
        await open();
        return bankAndWord();
      }))!;
      await t.binding.setSurfaceSize(const Size(420, 900));
      final before = appState.stats.played;
      await t.pumpWidget(
        MaterialApp(
          home: GamePage(
            bank: bank,
            mode: GameMode.afterDark,
            random: Random(1),
          ),
        ),
      );
      await t.pump();
      // (six guesses at most: won or lost, it is over)
      for (final w in ['crane', 'moist', 'pudgy', 'black', 'forth', 'jewel']) {
        await type(t, w);
      }
      await t.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
      await t.pump(const Duration(seconds: 3));
      await t.pumpAndSettle();
      expect(find.text(tr.darkNotKept), findsOneWidget);
      expect(find.byKey(const ValueKey('share-result')), findsNothing);
      expect(appState.history.games, isEmpty);
      expect(appState.stats.played, before);
      expect(appState.savedWords.words, isEmpty);
      final prefs = await SharedPreferences.getInstance();
      for (final key in prefs.getKeys()) {
        if (key == 'afterDark') continue;
        final kept = '${prefs.get(key)}';
        for (final w in bank.answers(5)) {
          expect(RegExp('\\b$w\\b').hasMatch(kept), isFalse, reason: key);
        }
      }
    });

    test('its words are not saved', () async {
      await open();
      final (_, word) = await bankAndWord();
      expect(appState.saveWord('en', word, null), isEmpty);
      expect(appState.savedWords.words, isEmpty);
    });
  });

  group('a versus of it', () {
    Map<String, Object?> versus({bool adult = true, String? puzzle}) => {
      'id': 'v1',
      'lang': 'en',
      'mode': adult ? 'afterDark' : 'classic',
      'ends': DateTime.now().millisecondsSinceEpoch + 86400000,
      'over': false,
      if (adult) 'adult': true,
      'puzzle': puzzle,
      'players': [
        {
          'player': {'id': 'me000000', 'you': true},
          'done': false,
        },
      ],
    };

    test('has the answers of the pack', () async {
      await open();
      final bank = await afterDarkBank(en);
      final p = VersusPuzzle.draw(bank, GameMode.afterDark, Random(3))!;
      expect(isAfterDark(p.answers.single, 'en'), isTrue);
      expect(versusMode(GameMode.afterDark, live: true), isTrue);
    });

    test('is in the list of who switched it on only', () async {
      await signIn();
      answer('GET /v1/versus', (_) {
        return {
          'versus': [versus()],
        };
      });
      await players.loadVersus();
      expect(players.versus, isEmpty);
      await dark.check('t');
      await players.loadVersus();
      expect(players.versus, hasLength(1));
      expect(players.versus!.single.adult, isTrue);
    });

    test(
      'that someone in it may not play is refused, with the reason',
      () async {
        await open();
        answer('POST /v1/versus', (_) => throw (403, 'adults_only'));
        final (asked, v) = await players.newVersus(
          lang: 'en',
          mode: GameMode.afterDark,
          puzzle: 'x',
          with_: ['ben00000'],
          live: false,
        );
        expect((asked, v), (Asked.adultsOnly, null));
      },
    );

    testWidgets('opened by its link by who has it off says why', (t) async {
      await t.runAsync(signIn);
      answer('GET /v1/versus', (_) => throw (403, 'adults_only'));
      await t.pumpWidget(
        const MaterialApp(
          onGenerateRoute: onGenerateRoute,
          home: Scaffold(body: Text('home')),
        ),
      );
      Navigator.of(t.element(find.text('home'))).pushNamed('/versus?id=v1');
      await t.pump();
      await t.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
      await t.pumpAndSettle();
      expect(find.text(tr.darkEveryone), findsOneWidget);
      await t.pump(const Duration(seconds: 5));
    });
  });
}
