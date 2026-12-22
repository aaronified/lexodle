import 'package:flutter/material.dart';

import 'help.dart';
import 'modes.dart';
import 'settings_button.dart';
import 'ui.dart';
import 'l10n/tr.dart';

/// The strategy guide of [mode]: headed paragraphs on how to play it well.
List<HelpSection> modeGuide(GameMode mode) => switch (mode) {
  GameMode.classic => [
    HelpSection(tr.learnGuideFirstGuesses, [
      tr.learnGuideCommonLetters,
      tr.learnGuideFinding,
      tr.learnGuideNewLetter,
    ], crop: 'opening'),
    HelpSection(tr.learnGuideMiddle, [
      tr.learnGuidePlaySplit,
      tr.learnGuideNotMerely,
      tr.learnGuideAtch,
    ], crop: 'groups'),
    HelpSection(tr.learnGuideEnd, [
      tr.learnGuideCount,
      tr.learnGuideWinAndSplit,
    ]),
  ],
  GameMode.quartet => [
    HelpSection(tr.learnGuideFourBoards, [
      tr.learnGuideAllFour,
      tr.learnGuideFirstNew,
      tr.learnGuideSplitKeys,
    ], crop: 'split'),
    HelpSection(tr.learnGuideOrder, [
      tr.learnGuideClearest,
      tr.learnGuideLettersOthers,
      tr.learnGuideLateOn,
    ]),
    HelpSection(tr.learnGuideTries, [
      tr.learnGuideFewMore,
      tr.learnGuideNoRepeat,
    ]),
  ],
  GameMode.relay => [
    HelpSection(tr.learnGuideRelayDouble, [
      tr.learnGuideLaterOpen,
      tr.learnGuideVaried,
    ], crop: 'relay'),
    HelpSection(tr.learnGuideFreeRides, [
      tr.learnGuideSolvedOpens,
      tr.learnGuidePreferNext,
    ]),
    HelpSection(tr.learnGuideLocks, [
      tr.learnGuideOnlyPlay,
      tr.learnGuideLocksClear,
      tr.learnGuideLetGo,
    ]),
  ],
  GameMode.lockdown => [
    HelpSection(tr.learnGuidePermanent, [
      tr.learnGuideStays,
      tr.learnGuideOtherTiles,
      tr.learnGuideFillLocked,
    ], crop: 'lockdown'),
    HelpSection(tr.learnGuideHearts, [
      tr.learnGuideHeartCost,
      tr.learnGuideCheckExists,
    ]),
    HelpSection(tr.learnGuideTries, [
      tr.learnGuideSixTries,
      tr.learnGuideFindEarly,
    ]),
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
    ], crop: tr.learnGuidePencil),
  ],
  GameMode.equations => [
    HelpSection(tr.learnGuideShape, [
      tr.learnGuideEquals,
      tr.learnGuideLongRow,
      tr.learnGuideLongAnswer,
    ], crop: 'equation'),
    HelpSection(tr.learnGuideFirstGuesses, [
      tr.learnGuideDigitsSigns,
      tr.learnGuideOneGuessSigns,
    ], crop: 'signs'),
    HelpSection(tr.learnGuideChecking, [
      tr.learnGuideWorkOut,
      tr.learnGuidePrecedence,
      tr.learnGuideNoZero,
      tr.learnGuideWrongFree,
    ]),
    HelpSection(tr.learnGuideUsing, [
      tr.learnGuideGreyDigit,
      tr.learnGuideSignPins,
      tr.learnGuideDivide,
    ]),
  ],
  GameMode.mastermind => [
    HelpSection(tr.learnGuidePromise, [
      tr.learnGuideFitsOne,
      tr.learnGuideShrinks,
      tr.learnGuideWinOne,
    ], crop: 'reply'),
    HelpSection(tr.learnGuideSplitting, [
      tr.learnGuideManySmall,
      tr.learnGuideOneGroup,
      tr.learnGuideBigLikelier,
      tr.learnGuideEndsSmall,
    ], crop: 'groups'),
    HelpSection(tr.learnGuideTwoPools, [
      tr.learnGuideRandom,
      tr.learnGuideLargest,
      tr.learnGuidePlanAll,
    ]),
  ],
  GameMode.themed => [
    HelpSection(tr.learnGuidePlaces, [
      tr.learnGuideArePlaces,
      tr.learnGuideKinds,
      tr.learnGuideEndings,
    ], crop: 'place'),
    HelpSection(tr.learnGuideInfoDot, [
      tr.learnGuideSmallI,
      tr.learnGuideWhatWhere,
      tr.learnGuideLearnKind,
    ]),
  ],
};

/// The strategy guide of [mode] as a page.
class ModeGuidePage extends StatelessWidget {
  const ModeGuidePage({super.key, required this.mode});
  final GameMode mode;

  @override
  Widget build(BuildContext context) => Title(
    title: '${mode.name}/learn/guide',
    color: Theme.of(context).colorScheme.surface,
    child: Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TablerIcon(
              'school',
              size: headerIconSize,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                tr.learnGuideTitle(mode.label),
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, letterSpacing: 1.5),
              ),
            ),
          ],
        ),
        actions: [const SettingsButton()],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              key: const ValueKey('mode-guide'),
              padding: const EdgeInsets.fromLTRB(19, 4, 19, 24),
              children: [
                for (final sec in modeGuide(mode))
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
