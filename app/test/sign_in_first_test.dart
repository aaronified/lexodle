// The first launch opens with signing in (or not), and someone who plays
// elsewhere goes on where they were.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/app_shell.dart';
import 'package:lexodle/first_run/first_run_flow.dart';
import 'package:lexodle/first_run/first_run_state.dart';
import 'package:lexodle/first_run/language_theme_page.dart';
import 'package:lexodle/first_run/sign_in_page.dart';
import 'package:lexodle/google_account.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/l10n/tr.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/profile.dart';
import 'package:lexodle/sync.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_sync_server.dart';
import 'support/fonts.dart';

class _Google extends GoogleAccount {
  _Google(String who) : token = idToken(who);
  String? token;
  @override
  Future<String?> pick() async => token;
  @override
  Future<void> forget() async {}
  @override
  Future<Uint8List?> mark() async => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final server = FakeServer();
  final webClientId = GoogleAccount.webClientId;
  late _Google google;
  var who = 0;
  Finder key(String k) => find.byKey(ValueKey(k));

  setUpAll(() async {
    await loadAppFonts();
    Sync.clientFactory = server.client;
  });

  Future<void> fresh() async {
    SharedPreferences.setMockInitialValues({});
    GoogleAccount.current = google = _Google('first$who');
    GoogleAccount.webClientId = webClientId;
    server
      ..offline = false
      ..others['GET /v1/player'] = ((_) => {
        'id': 'me000000',
        'name': 'robin',
        'icon': 'flame',
        'colour': 2,
        'named': true,
      })
      ..others['PUT /v1/player'] = (b) => {'id': 'me000000', ...b};
    await WordBank.languages();
    await appState.load();
    appState.forgetProgress();
    appState
      ..history = History()
      ..profile = Profile()
      ..lex.veteran = false
      ..stats.played = 0
      ..signInSkipped = false
      ..newUi = true
      ..setup(lang: 'en');
    appState.setFirstRunStage(0);
    FirstRunSignals.welcomeBack.value = false;
    await players.start();
    await appSync.start();
  }

  setUp(() async {
    who++;
    server
      ..accounts.clear()
      ..sessions.clear();
    await fresh();
  });

  tearDown(() async {
    server.offline = false;
    await appSync.signOut(clear: false);
    appSync.onJoined = null;
    appState.newUi = false;
    GoogleAccount.webClientId = webClientId;
    applyUiLang('en');
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> show(
    WidgetTester tester, {
    Size size = const Size(420, 900),
    double text = 1,
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        theme: buildTheme(Brightness.dark),
        scaffoldMessengerKey: appMessengerKey,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: const HomeSwitch(),
      ),
    );
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, String k) async {
    await tester.ensureVisible(key(k));
    await tester.tap(key(k));
    await settle(tester);
  }

  Future<void> rest(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 70));
  }

  /// The account as another device left it: two games, the last in German.
  Future<void> playedElsewhere() async {
    await appSync.signIn(google.token!);
    for (final (i, lang) in ['en', 'de'].indexed) {
      appState.recordHistory(
        lang: lang,
        mode: GameMode.classic,
        length: 5,
        tries: 6,
        pool: 3000,
        answers: ['slate'],
        won: true,
        now: DateTime(2026, 12, 20 + i),
        guesses: const [GuessRow(game: 0, n: 0, word: 'slate')],
      );
    }
    await appSync.sync();
    await appSync.signOut(clear: true);
    await fresh();
  }

  testWidgets('it can be skipped, and says where it is later', (tester) async {
    await show(tester);
    expect(find.byType(SignInPage), findsOneWidget);
    expect(key('google-button'), findsOneWidget);
    expect(tester.widget<SwitchListTile>(key('stay-anonymous')).value, isTrue);
    await tap(tester, 'sign-in-skip');
    expect(find.byType(LanguageThemePage), findsOneWidget);
    expect(find.text('you can sign in later in the “you” tab'), findsOneWidget);
    // (and the ways on are not under it)
    expect(
      tester.getBottomLeft(find.byType(SnackBar)).dy,
      lessThanOrEqualTo(tester.getTopLeft(key('start-playing')).dy),
    );
    await rest(tester);
    // not asked again when the app is opened anew
    await tester.runAsync(appState.load);
    await show(tester);
    expect(find.byType(LanguageThemePage), findsOneWidget);
    await rest(tester);
  });

  testWidgets('a new player goes on to the language page', (tester) async {
    await show(tester);
    await tap(tester, 'google-button');
    expect(players.signedIn, isTrue);
    expect(find.byType(LanguageThemePage), findsOneWidget);
    expect(find.textContaining('signed in.'), findsOneWidget);
    expect(appState.firstRunDone, isFalse);
    await rest(tester);
  });

  testWidgets('someone who plays elsewhere goes on where they were', (
    tester,
  ) async {
    await tester.runAsync(playedElsewhere);
    await show(tester);
    await tap(tester, 'google-button');
    await settle(tester);
    expect(find.byType(FirstRunFlow), findsNothing);
    expect(find.byType(AppShell), findsOneWidget);
    expect(appState.history.games, hasLength(2));
    expect(appState.lang, 'de');
    // the name and the icon of the other device, too
    expect(appState.profile.name, 'robin');
    expect(appState.profile.icon, 'flame');
    expect(find.text(tr.firstrunWelcomeBackName('robin')), findsOneWidget);
    await tap(tester, 'today-welcome-close');
    expect(key('today-welcome-back'), findsNothing);
    await rest(tester);
  });

  testWidgets('one who does not wait gets the games later', (tester) async {
    await tester.runAsync(playedElsewhere);
    await show(tester);
    server.offlineAfterSignIn = true;
    await tap(tester, 'google-button');
    expect(key('sign-in-wait'), findsOneWidget);
    await tap(tester, 'sign-in-start');
    expect(find.byType(AppShell), findsOneWidget);
    expect(key('today-welcome-back'), findsNothing);
    server.offline = false;
    await tester.runAsync(appSync.sync);
    await settle(tester);
    expect(appState.history.games, hasLength(2));
    expect(key('today-welcome-back'), findsOneWidget);
    await rest(tester);
  });

  testWidgets('an account with no games goes through the first run', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await appSync.signIn(google.token!);
      await appSync.sync();
      await appSync.signOut(clear: true);
      await fresh();
    });
    await show(tester);
    await tap(tester, 'google-button');
    await settle(tester);
    expect(appState.firstRunDone, isFalse);
    expect(find.byType(LanguageThemePage), findsOneWidget);
    await rest(tester);
  });

  testWidgets('with no connection it stays, and can be skipped', (
    tester,
  ) async {
    server.offline = true;
    await show(tester);
    await tap(tester, 'google-button');
    // (it is tried again before it is given up)
    for (var i = 0; i < 60 && !tester.any(find.text(tr.syncFailed)); i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(SignInPage), findsOneWidget);
    expect(find.text(tr.syncFailed), findsOneWidget);
    await tap(tester, 'sign-in-skip');
    expect(find.byType(LanguageThemePage), findsOneWidget);
    await rest(tester);
  });

  testWidgets('where there is no way to sign in it is not asked', (
    tester,
  ) async {
    GoogleAccount.webClientId = '';
    await show(tester);
    expect(find.byType(LanguageThemePage), findsOneWidget);
    await rest(tester);
  });

  testWidgets('the language can be changed there', (tester) async {
    await show(tester);
    await tap(tester, 'sign-in-language');
    expect(find.text('deutsch'), findsWidgets);
    await rest(tester);
  });

  testWidgets('nothing is cut off on a small phone in any language', (
    tester,
  ) async {
    for (final code in uiLangNames.keys) {
      applyUiLang(code);
      await show(tester, size: const Size(320, 568), text: 1.5);
      expect(tester.takeException(), isNull, reason: code);
      expect(find.text(tr.firstrunSkipSignIn), findsOneWidget);
    }
    await rest(tester);
  });
}
