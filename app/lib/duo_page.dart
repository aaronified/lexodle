import 'package:flutter/material.dart';

import 'help.dart' show HelpSection;
import 'l10n/tr.dart';
import 'modes.dart';

/// Duo plays on the screen of the quartet and the relay race (multi_game.dart);
/// what is its own goes here.

/// The lesson of duo: how to play it, from learn, Today's card and the first
/// run. [onTaught] when it was played through, [onClose] when it was left.
class DuoLessonPage extends StatelessWidget {
  const DuoLessonPage({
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
      title: Text(GameMode.duo.label),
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

/// The rules of duo in how to play.
HelpSection duoHelp() => HelpSection(tr.helpHeadRules, [tr.duoRule]);

/// The strategy guide of duo in learn.
List<HelpSection> duoGuide() => [
  HelpSection(GameMode.duo.label, [tr.duoIdea]),
];
