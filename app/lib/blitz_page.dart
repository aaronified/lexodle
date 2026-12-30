import 'package:flutter/material.dart';

import 'difficulty.dart';
import 'help.dart' show HelpSection;
import 'l10n/tr.dart';
import 'modes.dart';
import 'history.dart';
import 'words.dart';

/// What the game modes popup and the mode settings show for blitz, in the
/// place of the difficulty: the word length is its one choice.
Widget blitzSetup({
  required Language lang,
  required int length,
  required ValueChanged<int> onLength,
}) => DifficultyMatrix(
  compact: true,
  cellHeight: 22,
  key: const ValueKey('blitz-matrix'),
  tries: blitzMisses,
  levels: const [('per word', blitzMisses)],
  length: length,
  lengths: lang.lengths,
  available: lang.counts[length],
  onChanged: (_, n) => onLength(n),
);

/// A blitz run: word after word against a clock.
class BlitzPage extends StatefulWidget {
  const BlitzPage({super.key, required this.bank});

  final WordBank bank;

  @override
  State<BlitzPage> createState() => _BlitzPageState();
}

class _BlitzPageState extends State<BlitzPage> {
  @override
  Widget build(BuildContext context) =>
      Scaffold(appBar: AppBar(title: Text(GameMode.blitz.label)));
}

/// The lesson of blitz: how to play it, from learn, Today's card and the first
/// run. [onTaught] when it was played through, [onClose] when it was left.
class BlitzLessonPage extends StatelessWidget {
  const BlitzLessonPage({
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
      title: Text(GameMode.blitz.label),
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

/// The rules of blitz in how to play.
HelpSection blitzHelp() => HelpSection(tr.helpHeadRules, [tr.blitzRule]);

/// The strategy guide of blitz in learn.
List<HelpSection> blitzGuide() => [
  HelpSection(GameMode.blitz.label, [tr.blitzIdea]),
];

/// A finished blitz game opened from the history.
Widget blitzHistoryPage(WordBank bank, History history, GameRow g) =>
    Scaffold(appBar: AppBar(title: Text(GameMode.blitz.label)));
