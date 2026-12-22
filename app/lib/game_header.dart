import 'package:flutter/material.dart';

import 'daily.dart' show dailyDateLabel;
import 'mode_wheel.dart' show modeIconName;
import 'modes.dart';
import 'ui.dart';
import 'words.dart';

/// The title of a game screen, the same in every mode and centred: the flag of
/// the language (but for equations, which have none), the icon of the mode,
/// and the date of a daily or else the length and the tries ("5 · 6 tries").
/// No language name and no word "daily": the date says it is one. A screen
/// reader is told all of it in one heading ("english, classic, daily sat 24
/// oct", see [spokenTitle]).
Widget gameTitle(
  BuildContext context, {
  required Language language,
  required GameMode mode,
  required String text,
  bool daily = false,
}) {
  final c = Theme.of(context).colorScheme;
  final row = Row(
    mainAxisSize: MainAxisSize.min,
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      // an equation has no language: its title shows no flag
      if (mode != GameMode.equations) ...[
        FlagBadge(language.flag, size: 16),
        const SizedBox(width: 10),
      ],
      TablerIcon(modeIconName(mode), size: headerIconSize, color: c.primary),
      const SizedBox(width: 10),
      Flexible(
        child: Text(
          text,
          key: const ValueKey('game-title'),
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 14, letterSpacing: 1.5),
        ),
      ),
    ],
  );
  // (the bar makes it the heading of the page)
  return Semantics(
    label: spokenTitle(language, mode, text, daily: daily),
    excludeSemantics: true,
    child: row,
  );
}

/// What a screen reader says of a game's title: the language (an equation has
/// none), the mode, then the daily's date or the length and the tries.
String spokenTitle(
  Language language,
  GameMode mode,
  String text, {
  bool daily = false,
}) => [
  if (mode != GameMode.equations) language.name.toLowerCase(),
  mode.label,
  daily
      ? 'daily $text'
      : text.replaceFirst(
          ' · ',
          mode == GameMode.equations ? ' tiles, ' : ' letters, ',
        ),
].join(', ');

/// What the title says after the icon: the daily's date, or the length and
/// the tries. [date] is empty for an ordinary game and for a puzzle from a link;
/// a daily's date is shown as Today shows it (`fri 18 dec`).
String gameTitleText({
  required String date,
  required int length,
  required int tries,
  bool endless = false,
}) => date.isNotEmpty
    ? dailyDateLabel(date)
    : endless
    ? '$length · no limit'
    : '$length · $tries tries';

/// A button at the right of a game's top bar: an icon and a word, as a phone
/// shows a tooltip only on a long press (#300).
class HeaderButton extends StatelessWidget {
  const HeaderButton({
    super.key,
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onTap,
  });
  final String icon, label, tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(radiusElement),
          onTap: onTap,
          child: SizedBox(
            height: 48,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TablerIcon(icon, size: 18, color: ink),
                  const SizedBox(width: 6),
                  Text(label, style: TextStyle(fontSize: 13, color: ink)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The share of a finished game in the top bar, in the place of the rules: it
/// opens the same sheet as the end sheet's share.
class HeaderShareButton extends StatelessWidget {
  const HeaderShareButton({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => HeaderButton(
    key: const ValueKey('header-share'),
    icon: 'link',
    label: 'share',
    tooltip: 'share your game',
    onTap: onTap,
  );
}
