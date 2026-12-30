import 'package:flutter/material.dart';

import 'help.dart' show HelpSection;
import 'l10n/tr.dart';
import 'modes.dart';
import 'history.dart';
import 'words.dart';

/// A game of liar: one word, no limit, one false colour in every row but the
/// winning one.
class LiarPage extends StatefulWidget {
  const LiarPage({
    super.key,
    required this.bank,
    this.answer,
    this.practice = false,
    this.linkKey,
    this.replay = const [],
    this.played,
  });

  final WordBank bank;

  /// The word to find, when it was given (a link, a game played back); null
  /// to draw one.
  final String? answer;

  /// Listed in the history as not scored; nothing else is saved or counted.
  final bool practice;

  /// The identity of the shared game this is (see wordsGameKey), or null.
  final String? linkKey;

  /// Guesses played at once when the page opens.
  final List<String> replay;

  /// The history row of a game being played back.
  final GameRow? played;

  @override
  State<LiarPage> createState() => _LiarPageState();
}

class _LiarPageState extends State<LiarPage> {
  @override
  Widget build(BuildContext context) =>
      Scaffold(appBar: AppBar(title: Text(GameMode.liar.label)));
}

/// The lesson of liar: how to play it, from learn, Today's card and the first
/// run. [onTaught] when it was played through, [onClose] when it was left.
class LiarLessonPage extends StatelessWidget {
  const LiarLessonPage({
    super.key,
    required this.onTaught,
    required this.onClose,
  });

  final VoidCallback onTaught;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      automaticallyImplyLeading: false,
      title: Text(GameMode.liar.label),
      actions: [
        IconButton(
          key: const ValueKey('lesson-close'),
          tooltip: tr.firstrunClose,
          onPressed: onClose,
          icon: const Icon(Icons.close),
        ),
      ],
    ),
  );
}

/// The rules of liar in how to play.
HelpSection liarHelp() => HelpSection(tr.helpHeadRules, [tr.liarRule]);

/// The strategy guide of liar in learn.
List<HelpSection> liarGuide() => [
  HelpSection(GameMode.liar.label, [tr.liarIdea]),
];

/// A finished liar game opened from the history.
Widget liarHistoryPage(WordBank bank, History history, GameRow g) =>
    Scaffold(appBar: AppBar(title: Text(GameMode.liar.label)));
