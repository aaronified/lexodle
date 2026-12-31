import 'package:flutter/material.dart';

import 'help.dart';
import 'modes.dart';
import 'settings_button.dart';
import 'ui.dart';
import 'ui_kit.dart' show LearnTitle;
import 'l10n/tr.dart';

/// The strategy guide of [mode]: headed paragraphs on how to play it well.
List<HelpSection> modeGuide(GameMode mode) => switch (mode) {
  GameMode.duo => [
    HelpSection(tr.duoGuideBoth, [
      tr.duoGuideFirst,
      tr.duoGuideKeys,
    ], crop: 'halves'),
    HelpSection(tr.learnGuideOrder, [tr.duoGuideClear, tr.learnGuideLateOn]),
    HelpSection(tr.learnGuideTries, [tr.duoGuideTries]),
  ],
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
  GameMode.rescue => [
    HelpSection(
      tr.rescueGuideRead,
      sentencesOf([tr.rescueGuideGrey, tr.rescueGuideFew]),
      crop: 'given',
    ),
    HelpSection(tr.rescueGuideFind, sentencesOf([tr.rescueGuideSplit])),
  ],
  GameMode.blitz => [
    HelpSection(tr.blitzGuideTime, [
      tr.blitzGuideNew,
      tr.blitzGuideQuick,
      tr.blitzGuideEarly,
    ], crop: 'time'),
    HelpSection(tr.blitzGuideChain, [tr.blitzGuideShares]),
  ],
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
