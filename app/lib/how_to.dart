import 'package:flutter/material.dart';

import 'guess_input.dart';
import 'logic.dart';
import 'main.dart';
import 'modes.dart';
import 'routes.dart';
import 'settings_button.dart';
import 'ui.dart';
import 'wiki_links.dart';
import 'l10n/tr.dart';

/// The sentence [message] gives for [word], with the word in [style], wherever
/// the language puts it.
TextSpan _marked(
  String Function(String word) message,
  String word,
  TextStyle style,
) {
  const mark = '\u0001';
  final parts = message(mark).split(mark);
  return TextSpan(
    children: [
      for (final (i, part) in parts.indexed) ...[
        if (i > 0) TextSpan(text: word, style: style),
        TextSpan(text: part),
      ],
    ],
  );
}

/// How to play, kept short: the rule, the colours, the blanks and the cursor,
/// hints, the timer and streaks, and the one line of maths (every guess gains bits; skill, luck and risk). Anyone
/// who wants more follows the link to the wiki.
///
/// On a first visit ([onboarding]) a "start playing" button is pinned under it,
/// which starts a default UK English game. Opened later from the footer it is
/// only a reference page, so it never overrides what the player has chosen.
class HowToPage extends StatelessWidget {
  const HowToPage({super.key, this.onboarding = false});
  final bool onboarding;

  /// The game the button starts: UK English, five letters, normal tries,
  /// classic. It replaces this page, so back from the game
  /// is the menu.
  static void startDefaultGame(BuildContext context) {
    appState.setup(lang: 'en', length: 5, tries: 6, mode: GameMode.classic);
    Navigator.pushReplacementNamed(context, Routes.play);
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final dim = TextStyle(
      fontSize: captionSize,
      color: c.onSurface.withValues(alpha: .65),
    );

    /// One guess, submitted: every tile has its colour, as the colours only
    /// appear once a guess is in. A line under it for each colour.
    Widget colours() {
      const guess = 'weary';
      final marks = evaluate('wheel', guess);
      Widget line(int at, String Function(String letter) note) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text.rich(
          _marked(
            note,
            guess[at],
            const TextStyle(fontWeight: FontWeight.bold),
          ),
          style: const TextStyle(height: 1.4),
        ),
      );
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              key: const ValueKey('colours-row'),
              children: [
                for (var i = 0; i < guess.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: MarkTile(
                      guess[i],
                      seed: tileSeed(guess, i),
                      size: 44,
                      mark: marks[i],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            line(0, tr.helpInRight),
            line(1, tr.helpInWrong),
            line(2, tr.helpNotIn),
          ],
        ),
      );
    }

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 12),
      child: Text(text, style: const TextStyle(fontWeight: FontWeight.bold)),
    );

    /// A sentence with its name, at the start, in the accent.
    Widget term(String name, String Function(String term) what) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text.rich(
        _marked(
          what,
          name,
          TextStyle(fontWeight: FontWeight.bold, color: c.primary),
        ),
        style: const TextStyle(fontSize: 13, height: 1.4),
      ),
    );

    return Scaffold(
      appBar: AppBar(actions: [const SettingsButton()]),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      pageMargin,
                      pageTopGap,
                      pageMargin,
                      32,
                    ),
                    children: [
                      Text(
                        tr.helpHowToPlay,
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        tr.helpGuessInTries,
                        style: const TextStyle(fontSize: 16, height: 1.4),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        tr.helpRightLength,
                        style: const TextStyle(height: 1.4),
                      ),
                      const SizedBox(height: 18),
                      heading(tr.helpHeadColours),
                      colours(),
                      Text(tr.helpExamplesEnglish, style: dim),
                      const SizedBox(height: 22),
                      heading(tr.helpHeadBlanks),
                      const HowToTry(),
                      const SizedBox(height: 4),
                      const Divider(),
                      const SizedBox(height: 14),
                      heading(tr.helpHeadHints),
                      term(tr.helpTermHints, tr.helpHintsWhat),
                      // lex is the currency's name in every language
                      term('lex', tr.helpLexWhat),
                      term(tr.helpTermTimer, tr.helpTimerWhat),
                      term(tr.helpTermStreak, tr.helpStreakWhat),
                      const SizedBox(height: 4),
                      const Divider(),
                      const SizedBox(height: 14),
                      heading(tr.helpHeadMaths),
                      Text(
                        tr.helpMathsLine,
                        key: const ValueKey('maths-line'),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: c.primary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      term(tr.helpTermSkill, tr.helpSkillWhat),
                      term(tr.helpTermLuck, tr.helpLuckWhat),
                      term(tr.helpTermRisk, tr.helpRiskWhat),
                      const SizedBox(height: 4),
                      WikiLink(WikiPage.skillLuckRisk, label: tr.helpSkillLink),
                      WikiLink(WikiPage.howToPlay, label: tr.helpWikiRest),
                    ],
                  ),
                ),
                if (onboarding)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      pageMargin,
                      8,
                      pageMargin,
                      16,
                    ),
                    child: FilledButton(
                      onPressed: () => startDefaultGame(context),
                      child: Text(tr.helpStartPlaying),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One live example for the blanks, the cursor and the locks: a row of tiles
/// that works as the game's does, so a player can try it right there, with
/// touch alone (a phone has no keyboard): tap a tile to move the cursor, double
/// tap it to lock its letter, or to unlock it.
class HowToTry extends StatefulWidget {
  const HowToTry({super.key});

  @override
  State<HowToTry> createState() => _HowToTryState();
}

class _HowToTryState extends State<HowToTry> {
  static final _letters = {
    for (final c in 'abcdefghijklmnopqrstuvwxyz'.split('')) c,
  };
  late GuessInput _input = _start();

  /// `a ode` with the cursor on the blank, and nothing locked.
  GuessInput _start() {
    final g = GuessInput(5);
    for (final ch in 'a ode'.split('')) {
      g.type(ch == ' ' ? GuessInput.blank : ch, _letters);
    }
    g.select(1);
    return g;
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final locked = [
      for (var i = 0; i < 5; i++)
        if (_input.isLocked(i)) i,
    ];
    final at = _input.cursor;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            key: const ValueKey('try-row'),
            children: [
              for (var i = 0; i < 5; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: MarkTile(
                    _input.slot(i),
                    key: ValueKey('try-$i'),
                    seed: tileSeed('try', i),
                    size: 44,
                    cursor: i == at,
                    locked: _input.isLocked(i),
                    onTap: () => setState(() => _input.tap(i)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(tr.helpTryBlank, style: const TextStyle(height: 1.4)),
          const SizedBox(height: 6),
          Text(tr.helpTryCursor, style: const TextStyle(height: 1.4)),
          const SizedBox(height: 6),
          Text(
            tr.helpTryLock,
            key: const ValueKey('try-lock-note'),
            style: const TextStyle(height: 1.4),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  at >= 5
                      ? tr.helpCursorAfter
                      : locked.isEmpty
                      ? tr.helpCursorOn(at + 1)
                      : tr.helpCursorOnLocked(
                          at + 1,
                          locked.map((i) => i + 1).join(', '),
                        ),
                  key: const ValueKey('try-status'),
                  style: TextStyle(
                    fontSize: captionSize,
                    color: c.onSurface.withValues(alpha: .65),
                  ),
                ),
              ),
              TextButton(
                key: const ValueKey('try-reset'),
                onPressed: () => setState(() => _input = _start()),
                child: Text(tr.helpStartAgain),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
