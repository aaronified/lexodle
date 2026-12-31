import 'package:flutter/material.dart';

import 'help.dart';
import 'modes.dart';
import 'settings_button.dart';
import 'ui.dart';
import 'ui_kit.dart' show LearnTitle;
import 'l10n/tr.dart';

/// The strategy guide of [mode]: headed paragraphs on how to play it well.
/// Only blind and liar have one; learn has no other.
List<HelpSection> modeGuide(GameMode mode) => switch (mode) {
  GameMode.liar => [
    HelpSection(
      tr.liarGuideSpot,
      sentencesOf([tr.liarGuideOne, tr.liarGuideAgain, tr.liarGuideOther]),
      crop: 'lie',
    ),
    HelpSection(
      tr.liarGuideMark,
      sentencesOf([
        tr.liarGuideFollow,
        tr.liarGuideBack,
        tr.liarGuideSplit,
        tr.liarHelpRed,
      ]),
      crop: 'lie-marks',
    ),
  ],
  GameMode.blind => [
    HelpSection(tr.learnGuideCounts, [
      tr.learnGuideBothCounts,
      tr.learnGuideZero,
      tr.learnGuideAnagram,
    ], crop: 'counts'),
    HelpSection(tr.learnGuideComparing, [
      tr.learnGuideChangeOne,
      tr.learnGuideTotalUp,
      tr.learnGuideTotalDown,
      tr.learnGuidePlaceMatters,
    ], crop: 'compare'),
    HelpSection(tr.learnGuidePencil, [
      tr.learnGuidePencilWorked,
      tr.learnGuideRefuses,
      tr.learnGuideNotes,
    ], crop: 'pencil'),
  ],
  _ => const [],
};

/// The strategy guide of [mode] as a page.
class ModeGuidePage extends StatelessWidget {
  const ModeGuidePage({super.key, required this.mode, this.section});
  final GameMode mode;

  /// Only this section of the guide; null for all of it.
  final int? section;

  List<HelpSection> get _sections {
    final all = modeGuide(mode);
    final i = section;
    return i == null || i < 0 || i >= all.length ? all : [all[i]];
  }

  @override
  Widget build(BuildContext context) => Title(
    title: '${mode.name}/learn/guide',
    color: Theme.of(context).colorScheme.surface,
    child: Scaffold(
      appBar: AppBar(
        title: LearnTitle(tr.learnGuideTitle(mode.label)),
        actions: [const SettingsButton()],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              key: const ValueKey('mode-guide'),
              padding: const EdgeInsets.fromLTRB(
                pageMargin,
                pageTopGap,
                pageMargin,
                24,
              ),
              children: [
                for (final sec in _sections)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Caption(sec.heading),
                        const SizedBox(height: 8),
                        if (sec.crop != null) ...[
                          HelpCrop(sec.crop!),
                          const SizedBox(height: 8),
                        ],
                        for (final line in sec.lines)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(line),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
