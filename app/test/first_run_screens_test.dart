import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/first_run/gateway_page.dart';
import 'package:lexodle/first_run/modes_offer_page.dart';
import 'package:lexodle/first_run/modes_tour_page.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';

Widget _wrap(Widget w) => MaterialApp(home: w);

void main() {
  testWidgets('gateway buttons fire', (t) async {
    var okay = 0, replay = 0;
    await t.pumpWidget(
      _wrap(GatewayPage(onOkay: () => okay++, onReplay: () => replay++)),
    );
    await t.tap(find.text('okay'));
    await t.tap(find.text('replay'));
    expect([okay, replay], [1, 1]);
  });

  testWidgets('gateway points at you, not a help icon', (t) async {
    await t.pumpWidget(_wrap(GatewayPage(onOkay: () {}, onReplay: () {})));
    expect(find.textContaining('how to play classic'), findsWidgets);
    expect(
      find.text('open you, then tap how to play classic.'),
      findsOneWidget,
    );
    expect(find.text('you · learn'), findsOneWidget);
    expect(find.textContaining('help icon'), findsNothing);
  });

  testWidgets('the overview names every other mode, in loop order', (t) async {
    appState.lang = 'en';
    await t.pumpWidget(_wrap(ModesOfferPage(onLearn: () {}, onSkip: () {})));
    expect(
      find.textContaining(
        'lexodle has eight modes. you just played classic. '
        'the other seven:',
      ),
      findsOneWidget,
    );
    final others = [
      for (final m in GameMode.loopFor('en'))
        if (m != GameMode.classic) m,
    ];
    final ys = <double>[];
    for (final m in others) {
      expect(find.byKey(ValueKey('offer-mode-${m.name}')), findsOneWidget);
      expect(find.text(m.sub), findsOneWidget);
      ys.add(t.getTopLeft(find.byKey(ValueKey('offer-mode-${m.name}'))).dy);
    }
    expect(ys, [...ys]..sort());
    expect(find.byKey(const ValueKey('offer-mode-classic')), findsNothing);
    expect(
      find.textContaining('chooses which dailies you see and in what order'),
      findsOneWidget,
    );
  });

  testWidgets('the overview counts the modes of the language', (t) async {
    appState.lang = 'fr';
    await t.pumpWidget(_wrap(ModesOfferPage(onLearn: () {}, onSkip: () {})));
    expect(find.textContaining('lexodle has seven modes'), findsOneWidget);
    expect(find.textContaining('the other six'), findsOneWidget);
    expect(find.byKey(const ValueKey('offer-mode-themed')), findsNothing);
    appState.lang = 'en';
  });

  testWidgets('learn the modes fires; skip asks first', (t) async {
    appState.lang = 'en';
    var learn = 0, skip = 0;
    await t.pumpWidget(
      _wrap(ModesOfferPage(onLearn: () => learn++, onSkip: () => skip++)),
    );
    await t.tap(find.text('learn the modes'));
    expect(learn, 1);
    await t.tap(find.text('skip'));
    await t.pumpAndSettle();
    expect(find.text('skip the modes?'), findsOneWidget);
    expect(skip, 0);
    await t.tap(find.text('back'));
    await t.pumpAndSettle();
    expect(find.text('skip the modes?'), findsNothing);
    expect(skip, 0);
    await t.tap(find.text('skip'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('dialog-close')));
    await t.pumpAndSettle();
    expect(skip, 0);
    await t.tap(find.text('skip'));
    await t.pumpAndSettle();
    await t.tap(find.text('skip anyway'));
    await t.pumpAndSettle();
    expect(find.text('skip the modes?'), findsNothing);
    expect(skip, 1);
  });

  testWidgets('the skip dialog lists the game each mode opens on', (t) async {
    appState.lang = 'en';
    await t.pumpWidget(_wrap(ModesOfferPage(onLearn: () {}, onSkip: () {})));
    await t.tap(find.text('skip'));
    await t.pumpAndSettle();
    const opens = [
      (GameMode.quartet, '4 games'),
      (GameMode.lockdown, '7'),
      (GameMode.relay, '12'),
      (GameMode.blind, '14'),
      (GameMode.equations, '16'),
      (GameMode.mastermind, '19'),
      (GameMode.themed, '22'),
    ];
    final ys = <double>[];
    for (final (m, games) in opens) {
      final row = find.byKey(ValueKey('skip-opens-${m.name}'));
      expect(
        find.descendant(of: row, matching: find.text(games)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: row, matching: find.text(m.label)),
        findsOneWidget,
      );
      ys.add(t.getTopLeft(row).dy);
    }
    expect(ys, [...ys]..sort());
    expect(find.textContaining('more opens as you play'), findsOneWidget);
    // no geography outside english
    await t.tap(find.text('back'));
    await t.pumpAndSettle();
    appState.lang = 'fr';
    await t.pumpWidget(_wrap(ModesOfferPage(onLearn: () {}, onSkip: () {})));
    await t.tap(find.text('skip'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('skip-opens-themed')), findsNothing);
    expect(find.byKey(const ValueKey('skip-opens-mastermind')), findsOneWidget);
    appState.lang = 'en';
  });

  testWidgets('the tour has no geography without english', (t) async {
    appState.lang = 'fr';
    await t.pumpWidget(_wrap(ModesTourPage(onLearn: (_) {}, onDone: () {})));
    expect(find.byKey(const ValueKey('tour-dot-5')), findsOneWidget);
    expect(find.byKey(const ValueKey('tour-dot-6')), findsNothing);
    appState.lang = 'en';
  });

  testWidgets('tour: seven modes, swipe, learn, next, close, finish', (
    t,
  ) async {
    appState.lang = 'en';
    final learned = <GameMode>[];
    var done = 0;
    await t.pumpWidget(
      _wrap(ModesTourPage(onLearn: learned.add, onDone: () => done++)),
    );
    expect(find.byKey(const ValueKey('tour-dot-6')), findsOneWidget);
    expect(find.byKey(const ValueKey('tour-dot-7')), findsNothing);
    expect(find.text('quartet'), findsOneWidget);
    expect(find.byKey(const ValueKey('tour-finish')), findsNothing);
    await t.tap(find.byKey(const ValueKey('tour-learn')));
    expect(learned, [GameMode.quartet]);
    await t.drag(
      find.byKey(const ValueKey('tour-pages')),
      const Offset(-500, 0),
    );
    await t.pumpAndSettle();
    expect(find.text('relay race'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('tour-learn')));
    expect(learned.last, GameMode.relay);
    for (var i = 0; i < 5; i++) {
      await t.tap(find.byKey(const ValueKey('tour-next')));
      await t.pumpAndSettle();
    }
    expect(find.text('geography'), findsOneWidget);
    expect(find.byKey(const ValueKey('tour-next')), findsNothing);
    await t.tap(find.byKey(const ValueKey('tour-close')));
    await t.tap(find.byKey(const ValueKey('tour-finish')));
    expect(done, 2);
  });

  testWidgets('tour: the card sits at the top, learn and next stay put', (
    t,
  ) async {
    appState.lang = 'en';
    await t.pumpWidget(_wrap(ModesTourPage(onLearn: (_) {}, onDone: () {})));
    final nav = find.byKey(const ValueKey('tour-nav'));
    final navAt = t.getTopLeft(nav);
    final nameAt = t.getTopLeft(
      find.byKey(const ValueKey('tour-name-quartet')),
    );
    final learnSize = t.getSize(find.byKey(const ValueKey('tour-learn')));
    final nextSize = t.getSize(find.byKey(const ValueKey('tour-next')));
    expect(learnSize.height, 48);
    expect(nextSize.width, greaterThan(learnSize.width * 1.8));
    // the learn and next row is one row
    expect(
      t.getTopLeft(find.byKey(const ValueKey('tour-learn'))).dy,
      t.getTopLeft(find.byKey(const ValueKey('tour-next'))).dy,
    );
    // the current dot is the long one (24 wide, 4 of margin each side)
    expect(t.getSize(find.byKey(const ValueKey('tour-dot-0'))).width, 32);
    expect(t.getSize(find.byKey(const ValueKey('tour-dot-1'))).width, 16);
    // mastermind has the longest rule: name and row do not move
    for (var i = 0; i < 5; i++) {
      await t.tap(find.byKey(const ValueKey('tour-next')));
      await t.pumpAndSettle();
    }
    expect(find.text('mastermind'), findsOneWidget);
    expect(t.getTopLeft(nav), navAt);
    expect(
      t.getTopLeft(find.byKey(const ValueKey('tour-name-mastermind'))).dy,
      nameAt.dy,
    );
    expect(t.getSize(find.byKey(const ValueKey('tour-dot-5'))).width, 32);
    expect(t.getSize(find.byKey(const ValueKey('tour-dot-0'))).width, 16);
  });
}
