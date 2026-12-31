import 'package:flutter/material.dart';

import 'blitz.dart';
import 'daily.dart' show mastermindDailyTries;
import 'equations.dart' show equationsAllowTimesZero, equationsAllowZero;
import 'hearts.dart';
import 'game_header.dart';
import 'given_rows.dart';
import 'keyboard.dart' show SplitKey;
import 'liar_mark.dart';
import 'logic.dart';
import 'modes.dart';
import 'ui.dart';
import 'l10n/tr.dart';

/// One part of a mode's how to play: a heading, a crop of the real screen (when
/// it has one) and a few short lines.
class HelpSection {
  const HelpSection(this.heading, this.lines, {this.crop});
  final String heading;
  final List<String> lines;

  /// What the crop shows, by name (see [HelpCrop]); null for lines alone.
  final String? crop;
}

/// [lines] with each sentence on a line of its own.
List<String> sentencesOf(List<String> lines) => [
  for (final l in lines) ...l.split(_afterStop),
];
final _afterStop = RegExp(r'(?<=\.) ');

/// How to play [mode], as short lines under headings, each with a crop of the
/// screen where one says more than words. The typing, spaces, locks and erase
/// are part of playing it. [daily] adds what a daily is.
List<HelpSection> modeHelp(GameMode mode, {bool daily = false}) {
  final blind = mode == GameMode.blind;
  HelpSection rule(List<String> lines, String crop) =>
      HelpSection(tr.helpHeadRules, lines, crop: crop);
  final rules = switch (mode) {
    GameMode.classic => rule([tr.helpFindWord, tr.helpRealWord], 'colours'),
    GameMode.quartet => rule([
      tr.helpQuartetWords,
      tr.helpQuartetKeys,
      tr.helpQuartetDrop,
      tr.helpQuartetHint,
    ], 'split'),
    GameMode.relay => rule([
      tr.helpRelayWords,
      tr.helpRelayOpens,
      tr.helpRelayEarlier,
    ], 'relay'),
    GameMode.lockdown => rule([
      tr.helpLockdownLocks,
      tr.helpLockdownHeart,
      tr.helpLockdownLose,
    ], 'lockdown'),
    GameMode.blind => rule([
      tr.helpFindWord,
      tr.helpBlindCounts,
      tr.helpRealWord,
    ], 'counts'),
    GameMode.equations => rule([
      tr.helpEquationFind,
      tr.helpEquationSum,
      tr.helpEquationOrder,
      equationsAllowZero() ? tr.helpEquationLeading : tr.helpEquationZero,
      if (!equationsAllowTimesZero()) ...sentencesOf([tr.helpEquationUseZero]),
    ], 'equation'),
    GameMode.mastermind => rule([
      tr.helpMasterNoWord,
      tr.helpMasterReply,
      tr.helpMasterLeft,
      tr.helpMasterLimit(mastermindDailyTries),
    ], 'reply'),
    GameMode.duo => rule(
      sentencesOf([tr.duoRule, tr.duoHelpKeys, tr.helpQuartetHint]),
      'halves',
    ),
    GameMode.rescue => rule(
      sentencesOf([tr.rescueRule, tr.rescueHelpCount]),
      'given',
    ),
    GameMode.liar => rule(
      sentencesOf([
        tr.liarRule,
        tr.liarHelpMark,
        tr.liarHelpOnce,
        tr.liarHelpKeys,
        tr.liarHelpSplit,
        tr.liarHelpRed,
      ]),
      'lie-rules',
    ),
    GameMode.blitz => rule(
      sentencesOf([
        tr.blitzRule,
        '${tr.blitzRuleClue}: ${tr.blitzGain(blitzClueGain(0))}. '
            '${tr.blitzRuleLess(1, blitzClueGain(1000))}.',
        '${tr.blitzRuleSolve}: ${tr.blitzGain(blitzSolveGain(0))}. '
            '${tr.blitzRuleLess(2, blitzSolveGain(1000))}.',
        tr.blitzHelpMiss,
        tr.blitzHelpChain,
        tr.blitzHelpPause,
      ]),
      'time',
    ),
    GameMode.themed => rule([
      tr.helpPlacesWords,
      tr.helpPlacesOnly,
      tr.helpPlacesInfo,
    ], 'place'),
  };
  return [
    rules,
    if (mode == GameMode.mastermind)
      HelpSection(tr.helpHeadPool, [tr.helpPoolRandom, tr.helpPoolLargest]),
    if (blind)
      HelpSection(tr.helpHeadPencil, [
        tr.helpPencilTap,
        tr.helpPencilCtrl,
      ], crop: 'pencil'),
    if (blind)
      HelpSection(tr.helpHeadDots, [
        tr.helpDotsObvious,
        tr.helpDotsPlain,
        tr.helpDotsAsThere,
        tr.helpDotsRed,
      ]),
    HelpSection(tr.helpHeadTyping, [
      tr.helpTypingKeys,
      tr.helpTypingCursor,
      tr.helpTypingSpaceDrag,
      tr.helpTypingClear,
    ]),
    HelpSection(tr.helpHeadSpaces, [tr.helpSpacesBlank], crop: 'blank'),
    HelpSection(tr.helpHeadLocks, [
      tr.helpLocksTile,
      // (a green of liar may be the lie: its guesses lock nothing)
      if (blind)
        tr.helpLocksCounts
      else if (mode != GameMode.liar)
        tr.helpLocksGuesses,
      if (mode == GameMode.relay) tr.helpLocksRelay,
    ], crop: blind ? 'locks-blind' : 'locks'),
    HelpSection(tr.helpHeadErase, [
      tr.helpEraseSwipe,
      tr.helpEraseShift,
    ], crop: 'erase'),
    if (daily) HelpSection(tr.helpHeadDaily, [tr.helpDailySame]),
  ];
}

/// The crops of the help: pieces of the real screen, drawn with the game's own
/// tile at a small size, in the scheme's colours.
class HelpCrop extends StatelessWidget {
  const HelpCrop(this.kind, {super.key});
  final String kind;

  static const _size = 32.0;

  static Widget _tile(
    String ch, {
    Mark? mark,
    bool cursor = false,
    bool locked = false,
    bool wrong = false,
    int? seed,
  }) => MarkTile(
    ch,
    seed: seed,
    size: _size,
    mark: mark,
    cursor: cursor,
    locked: locked,
    wrong: wrong,
  );

  static Widget _row(List<Widget> tiles) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final (i, t) in tiles.indexed) ...[
        if (i > 0) const SizedBox(width: 5),
        t,
      ],
    ],
  );

  static Widget _word(String w, [List<Mark?>? marks]) => _row([
    for (var i = 0; i < w.length; i++)
      _tile(w[i], mark: marks == null ? null : marks[i], seed: tileSeed(w, i)),
  ]);

  Widget _arrow(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 6),
    child: Icon(
      Icons.arrow_right,
      size: 20,
      color: Theme.of(context).colorScheme.onSurface
          .withValues(alpha: dimAlpha),
    ),
  );

  Widget _label(BuildContext context, String text) => Text(
    text,
    style: TextStyle(
      fontSize: captionSize,
      color: Theme.of(context).colorScheme.onSurface
          .withValues(alpha: dimAlpha),
    ),
  );

  /// A colour chip and what it says.
  Widget _legend(BuildContext context, Mark m, String text) {
    return Row(
      children: [
        MarkSquare(m, size: 12, radius: 2),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
      ],
    );
  }

  Widget _legends(BuildContext context, {bool grey = true}) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Column(
      children: [
        _legend(context, Mark.correct, tr.helpLegendCorrect),
        const SizedBox(height: 6),
        _legend(context, Mark.present, tr.helpLegendPresent),
        if (grey) ...[
          const SizedBox(height: 6),
          _legend(context, Mark.absent, tr.helpLegendAbsent),
        ],
      ],
    ),
  );

  /// The framed box a crop sits in, as on the real screen: hairline, small
  /// corners.
  Widget _frame(BuildContext context, List<Widget> children) {
    final c = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.surfaceContainerHighest,
        border: Border.fromBorderSide(hairline(c)),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: 10,
        children: children,
      ),
    );
  }

  /// A tile marked as the lie, with what it said in its corner.
  List<Widget> _lieCrop(BuildContext context) {
    const g = Mark.correct, y = Mark.present, a = Mark.absent;
    return [
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _word('cra', [a, y, g]),
          const SizedBox(width: 6),
          LiarMark(
            said: a,
            size: 28,
            child: _tile('n', mark: y),
          ),
          const SizedBox(width: 6),
          _tile('e', mark: a),
        ],
      ),
      const SizedBox(width: 12),
      _label(context, tr.liarCropLie),
    ];
  }

  /// A split key, and two tiles that cannot both be right.
  List<Widget> _marksCrop(BuildContext context) => [
    Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SplitKey('e', Mark.correct),
        const SizedBox(width: 12),
        Flexible(child: _label(context, tr.liarCropSplit)),
      ],
    ),
    const SizedBox(width: 14),
    Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _row([
          _tile('a', mark: Mark.correct, wrong: true),
          _tile('t', mark: Mark.absent),
        ]),
        const SizedBox(width: 14),
        _row([
          _tile('a', mark: Mark.absent, wrong: true),
          _tile('n', mark: Mark.absent),
        ]),
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    const g = Mark.correct, y = Mark.present, a = Mark.absent;
    switch (kind) {
      case 'opening':
        return _frame(context, [
          _word('crane', [a, y, g, a, y]),
          const SizedBox(width: 12),
          _label(context, tr.helpCropNewLetters),
          const SizedBox(width: 12),
          _word('eerie', [a, a, a, a, a]),
          const SizedBox(width: 12),
          _label(context, tr.helpCropRepeats),
        ]);
      case 'groups':
        return _frame(context, [
          _word('batch'),
          _label(context, '  '),
          _word('catch'),
          _label(context, '  '),
          _word('match'),
          _label(context, '  '),
          _word('patch'),
          const SizedBox(width: 12),
          _label(context, tr.helpCropGroups),
        ]);
      case 'compare':
        return _frame(context, [
          _word('crane'),
          _row([_tile('1', mark: g), _tile('2', mark: y)]),
          const SizedBox(width: 14),
          _word('crate'),
          _row([_tile('1', mark: g), _tile('1', mark: y)]),
        ]);
      case 'signs':
        return _frame(context, [
          _word('4+5×7', [g, y, a, a, a]),
          const SizedBox(width: 12),
          _label(context, tr.helpCropSigns),
        ]);
      case 'colours':
        return Column(
          children: [
            _frame(context, [
              _word('crane', [a, y, g, a, a]),
            ]),
            _legends(context),
          ],
        );
      case 'counts':
        return Column(
          children: [
            _frame(context, [
              _word('crane'),
              const SizedBox(width: 14),
              _row([_tile('1', mark: g), _tile('1', mark: y)]),
            ]),
            _legends(context, grey: false),
          ],
        );
      case 'split':
        return _frame(context, [
          // one key, cut in four: what each board says about the letter
          _row([_tile('e', mark: g), _tile('e', mark: y)]),
          const SizedBox(width: 10),
          _row([_tile('e', mark: a), _tile('e')]),
          const SizedBox(width: 12),
          _label(context, tr.helpCropSplit),
        ]);
      case 'halves':
        return _frame(context, [
          // one key, cut in two: what each board says about the letter
          _row([_tile('e', mark: g), _tile('e', mark: y)]),
          const SizedBox(width: 12),
          _label(context, tr.duoCropSplit),
        ]);
      case 'lie':
        return _frame(context, _lieCrop(context));
      case 'lie-marks':
        return _frame(context, _marksCrop(context));
      case 'lie-rules':
        return _frame(context, [
          ..._lieCrop(context),
          const SizedBox(width: 14),
          ..._marksCrop(context),
        ]);
      case 'given':
        return _frame(context, [
          // a word the game opened with, on its panel, and the player's row
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GivenRows(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: _word('moist', [a, a, a, a, y]),
                ),
              ),
              _word('trace', [y, g, g, y, g]),
            ],
          ),
          const SizedBox(width: 17),
          _label(context, tr.rescueCropGiven),
        ]);
      case 'time':
        return _frame(context, [
          _word('crane', [a, y, g, a, a]),
          const SizedBox(width: 12),
          _label(context, tr.blitzCropTime),
        ]);
      case 'relay':
        return _frame(context, [
          _row([
            _tile('1', cursor: true),
            _tile('2', locked: true),
            _tile('3', locked: true),
            _tile('4', locked: true),
          ]),
          const SizedBox(width: 12),
          _label(context, tr.helpCropRelay),
        ]);
      case 'lockdown':
        return _frame(context, [
          _row([
            _tile('c', mark: g, locked: true),
            _tile('r'),
            _tile('a', mark: g, locked: true),
            _tile('n'),
            _tile('e'),
          ]),
          const SizedBox(width: 14),
          const HeartsRow(total: 5, left: 4),
        ]);
      case 'equation':
        return Column(
          children: [
            _frame(context, [
              _word('4×5=20', [g, a, y, g, a, a]),
            ]),
            _legends(context, grey: false),
          ],
        );
      case 'reply':
        return _frame(context, [
          _word('crane', [a, y, g, a, a]),
          _arrow(context),
          _label(context, tr.helpCropReply),
        ]);
      case 'place':
        return _frame(context, [
          _word('spain'),
          const SizedBox(width: 10),
          Container(
            width: 20,
            height: 20,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: c.surfaceContainerHighest,
            ),
            child: Text(
              'i',
              style: TextStyle(
                fontSize: captionSize,
                height: 1,
                fontStyle: FontStyle.italic,
                fontWeight: FontWeight.bold,
                color: c.onSurface.withValues(alpha: dimAlpha),
              ),
            ),
          ),
        ]);
      case 'pencil':
        return _frame(context, [
          _tile('s'),
          _arrow(context),
          _tile('s', mark: g),
          _arrow(context),
          _tile('s', mark: y),
          _arrow(context),
          _tile('s', mark: a),
        ]);
      case 'blank':
        return _frame(context, [
          _row([
            _tile('c'),
            _tile('r'),
            _tile(' ', cursor: true),
            _tile('n'),
            _tile('e'),
          ]),
        ]);
      case 'locks':
        return _frame(context, [
          _tile('a'),
          _label(context, ' ×2'),
          _arrow(context),
          _tile('a', locked: true),
          const SizedBox(width: 16),
          _row([_tile('c', mark: g), _tile('r', mark: a), _tile('a', mark: g)]),
          _label(context, ' ×2'),
          _arrow(context),
          _row([_tile('c', locked: true), _tile(''), _tile('a', locked: true)]),
        ]);
      case 'locks-blind':
        return _frame(context, [
          _tile('a'),
          _label(context, ' ×2'),
          _arrow(context),
          _tile('a', locked: true),
          const SizedBox(width: 16),
          _row([_tile('1', mark: g), _tile('1', mark: y)]),
          _label(context, ' ×2'),
          _arrow(context),
          _row([_tile(''), _tile('r', locked: true), _tile('')]),
        ]);
      case 'erase':
        return _frame(context, [
          Column(
            children: [
              _word('cra'),
              const SizedBox(height: 6),
              Icon(Icons.arrow_back, size: 26, color: c.primary),
            ],
          ),
        ]);
    }
    return const SizedBox();
  }
}

/// The help button of a game screen, at the top right: the rules of [mode].
/// It is the icon alone (the date of the title needs the room, #426), named
/// "rules" for a screen reader; its tooltip shows on a long press (#300).
class ModeHelpButton extends StatelessWidget {
  const ModeHelpButton({super.key, required this.mode, this.daily = false});
  final GameMode mode;
  final bool daily;

  @override
  Widget build(BuildContext context) => HeaderButton(
    key: const ValueKey('help-button'),
    icon: 'info-circle',
    spoken: tr.helpRulesSpoken,
    tooltip: tr.helpHowToPlay,
    onTap: () => showModeHelp(context, mode, daily: daily),
  );
}

/// Shows how to play [mode] in a dialog.
Future<void> showModeHelp(
  BuildContext context,
  GameMode mode, {
  bool daily = false,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => HairlineDialog(
      key: const ValueKey('help-dialog'),
      title: tr.helpDialogTitle(mode.label),
      closeKey: const ValueKey('help-close'),
      closeTooltip: tr.helpClose,
      children: [
        for (final s in modeHelp(mode, daily: daily))
          Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Caption(s.heading),
                const SizedBox(height: 8),
                if (s.crop != null) ...[
                  HelpCrop(s.crop!),
                  const SizedBox(height: 8),
                ],
                for (final line in s.lines)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(line),
                  ),
              ],
            ),
          ),
      ],
    ),
  );
}
