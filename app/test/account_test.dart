import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/account.dart';
import 'package:lexodle/google_account.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/profile.dart';
import 'package:lexodle/sync.dart';
import 'package:lexodle/words.dart';
import 'package:lexodle/you_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_sync_server.dart';

/// Google with one account to pick; null is a picker closed.
class FakeGoogle extends GoogleAccount {
  FakeGoogle(String who) : token = idToken(who);
  String? token;
  int forgotten = 0;

  @override
  Future<String?> pick() async => token;

  @override
  Future<void> forget() async => forgotten++;

  @override
  Future<Uint8List?> mark() async => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final webClientId = GoogleAccount.webClientId;
  // (the app makes its client once, so there is one server for the file)
  final server = FakeServer();
  late FakeGoogle google;
  // (another player each time, as the app remembers the last one)
  var players = 0;
  late String me;

  setUpAll(() => Sync.clientFactory = server.client);

  setUp(() async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    server
      ..accounts.clear()
      ..sessions.clear()
      ..others.clear()
      ..tooOld = false;
    server.others['GET /v1/player'] = (_) => {'id': 'me000000'};
    server.others['PUT /v1/player'] = (b) => {'id': 'me000000', ...b};
    GoogleAccount.current = google = FakeGoogle(me = 'player${++players}');
    GoogleAccount.webClientId = webClientId;
    await WordBank.languages();
    await appState.load();
    appState.forgetProgress();
    appState.profile = Profile(name: 'zed');
    await appSync.start();
  });

  tearDown(() => appSync.signOut());

  final button = find.byKey(const ValueKey('google-button'));
  final status = find.byKey(const ValueKey('account-status'));
  Finder key(String k) => find.byKey(ValueKey(k));

  Future<void> show(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: appNavigatorKey,
        home: const Scaffold(body: YouPage()),
      ),
    );
    await tester.pump();
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  /// Lets a toast go, whose timer would outlive the test.
  Future<void> rest(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 12));
    await tester.pumpAndSettle();
  }

  void play() => appState.recordHistory(
    lang: 'en',
    mode: GameMode.classic,
    length: 5,
    tries: 6,
    pool: 3000,
    answers: ['slate'],
    won: true,
    guesses: const [GuessRow(game: 0, n: 0, word: 'slate')],
  );

  test('the app and the server know the same ID from Google', () {
    final server = File('../server/wrangler.jsonc').readAsStringSync();
    expect(webClientId, endsWith('.apps.googleusercontent.com'));
    expect(server, contains('"GOOGLE_CLIENT_ID": "$webClientId"'));
  });

  testWidgets('without an ID from Google there is no word of signing in', (
    tester,
  ) async {
    GoogleAccount.webClientId = '';
    await show(tester);
    expect(button, findsNothing);
    expect(status, findsNothing);
  });

  testWidgets('one tap signs in, and the card says how syncing goes', (
    tester,
  ) async {
    await show(tester);
    expect(
      find.textContaining('others see your name, picture and how you did'),
      findsOneWidget,
    );
    await tap(tester, button);
    expect(button, findsNothing);
    expect(tester.widget<Text>(status).data, 'synced · just now');
  });

  testWidgets('a closed picker changes nothing', (tester) async {
    google.token = null;
    await show(tester);
    await tap(tester, button);
    expect(button, findsOneWidget);
    expect(server.accounts, isEmpty);
  });

  testWidgets('games on the device are added when they are the player’s', (
    tester,
  ) async {
    play();
    await show(tester);
    await tap(tester, button);
    expect(find.textContaining('this device has 1 game.'), findsOneWidget);
    expect(server.accounts[me]!.games, isEmpty);
    await tap(tester, key('account-add'));
    expect(server.accounts[me]!.games, hasLength(1));
    expect(status, findsOneWidget);
  });

  testWidgets('with no name one can be added, and it is optional', (
    tester,
  ) async {
    appState.profile = Profile();
    await show(tester);
    expect(key('name-offer'), findsNothing);
    await tap(tester, button);
    expect(find.text('add a name (optional)'), findsOneWidget);
    await tap(tester, key('name-offer'));
    await tester.enterText(key('profile-name'), 'ada');
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(key('name-offer'), findsNothing);
  });

  testWidgets('and are left alone when they are not', (tester) async {
    play();
    await show(tester);
    await tap(tester, button);
    // (the popup scrolls on a short screen, as this one is)
    await tester.ensureVisible(key('account-not-mine'));
    await tap(tester, key('account-not-mine'));
    expect(button, findsOneWidget);
    expect(server.accounts, isEmpty);
    expect(google.forgotten, 1);
    expect(appState.history.games, hasLength(1));
  });

  testWidgets('signing out can take the games along', (tester) async {
    await show(tester);
    await tap(tester, button);
    play();
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(server.accounts[me]!.games, hasLength(1));
    await tap(tester, key('account-line'));
    expect(find.text('$me@example.com'), findsOneWidget);
    await tap(tester, key('account-sign-out'));
    await tap(tester, key('account-out-clear'));
    expect(button, findsOneWidget);
    expect(appState.history.games, isEmpty);
    expect(server.accounts[me]!.games, hasLength(1));
    await rest(tester);
  });

  testWidgets('deleting the account asks first, and keeps the games here', (
    tester,
  ) async {
    play();
    await show(tester);
    await tap(tester, button);
    await tap(tester, key('account-add'));
    await tap(tester, key('account-line'));
    await tap(tester, key('account-delete'));
    expect(server.accounts, isNotEmpty);
    await tap(tester, key('account-delete-yes'));
    expect(server.accounts, isEmpty);
    expect(button, findsOneWidget);
    expect(appState.history.games, hasLength(1));
    await rest(tester);
  });

  testWidgets('a version too old is told to update, once a day', (
    tester,
  ) async {
    await show(tester);
    await tap(tester, button);
    server.tooOld = true;
    unawaited(appSync.sync());
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(status).data, 'update to sync again');
    offerServerUpdate();
    await tester.pumpAndSettle();
    expect(find.text('you must update'), findsOneWidget);
    await tap(tester, key('account-later'));
    offerServerUpdate();
    await tester.pumpAndSettle();
    expect(find.text('you must update'), findsNothing);
  });
}
