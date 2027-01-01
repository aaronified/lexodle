import 'package:flutter/material.dart';

import 'daily.dart' show dailyDateLabel;
import 'help.dart' show ModeHelpButton;
import 'l10n/tr.dart';
import 'mode_wheel.dart' show modeIconName;
import 'modes.dart';
import 'ui.dart';
import 'words.dart';

/// Keeps what a build made for as long as what it was made from is the same,
/// so that the next build hands the framework the very same widget and the
/// framework skips it.
class Reuse<T extends Object> {
  Object? _from;
  T? _made;

  T call(Object from, T Function() make) {
    final made = _made;
    if (made != null && from == _from) return made;
    _from = from;
    return _made = make();
  }
}

/// The app bar of a game page, the same widget from one build to the next
/// while its title, its button and the strip under it are the same: a build of
/// the page (one per typed letter) then builds none of it again. The title and
/// the button are kept apart from the bar, so a strip that changes builds
/// only itself and the bar around them.
class GameBarReuse {
  final _title = Reuse<Widget>();
  final _actions = Reuse<List<Widget>>();
  final _bar = Reuse<AppBar>();

  /// The bar: [gameTitle] in the middle, the share button when [onShare] is
  /// given and the rules of the mode otherwise, and [bottom] under them.
  /// [onShare] must do the same thing from one build to the next.
  AppBar call(
    BuildContext context, {
    required Language language,
    required GameMode mode,
    required String text,
    required bool daily,
    VoidCallback? onShare,
    PreferredSizeWidget? bottom,
  }) {
    // (all that gameTitle reads of the page: its colour, its width, the words)
    final title = _title(
      (
        language,
        mode,
        text,
        daily,
        Theme.of(context).colorScheme.primary,
        MediaQuery.sizeOf(context).width,
        tr,
      ),
      () => gameTitle(
        context,
        language: language,
        mode: mode,
        daily: daily,
        text: text,
      ),
    );
    final actions = _actions(
      (onShare != null, mode, daily, tr),
      () => [
        if (onShare != null)
          HeaderShareButton(onTap: onShare)
        else
          ModeHelpButton(mode: mode, daily: daily),
      ],
    );
    return _bar(
      (title, actions, bottom),
      () => AppBar(
        actions: actions,
        bottom: bottom,
        centerTitle: true,
        title: title,
      ),
    );
  }
}

/// The title of a game screen, the same in every mode and centred: the flag of
/// the language (but for equations, which have none), the icon of the mode,
/// and the date of a daily or else the length and the tries
/// ("5 letters · 6 tries"), on two lines where the bar is narrow.
/// No language name and no word "daily": the date says it is one. A screen
/// reader is told all of it in one heading ("english, classic, daily sat 24
/// oct", see [spokenTitle]).
Widget gameTitle(
  BuildContext context, {
  required Language language,
  required GameMode mode,
  required String text,
  bool daily = false,
  // of a mode the player made: its own icon and name, in the place of [mode]'s
  String? icon,
  String? name,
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
      TablerIcon(
        icon ?? modeIconName(mode),
        size: headerIconSize,
        color: c.primary,
      ),
      const SizedBox(width: 10),
      Flexible(
        child: Text(
          text,
          key: const ValueKey('game-title'),
          maxLines: 2,
          textAlign: TextAlign.center,
          // as wide as its longest line, so that the row stays in the middle
          textWidthBasis: TextWidthBasis.longestLine,
          overflow: TextOverflow.ellipsis,
          style: barTitleStyle,
        ),
      ),
    ],
  );
  // (the bar makes it the heading of the page)
  return Semantics(
    label: spokenTitle(language, mode, text, daily: daily, name: name),
    excludeSemantics: true,
    // no wider than the room that keeps it in the middle of the bar (a back
    // button and the title's spacing on each side)
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width - 2 * (kToolbarHeight + 16),
      ),
      child: row,
    ),
  );
}

/// What a screen reader says of a game's title: the language (an equation has
/// none), the mode, then the daily's date or the length and the tries.
String spokenTitle(
  Language language,
  GameMode mode,
  String text, {
  bool daily = false,
  String? name,
}) => [
  if (mode != GameMode.equations) language.name.toLowerCase(),
  name ?? mode.label,
  daily ? tr.gameDailyOf(text) : text.replaceFirst(' · ', ', '),
].join(', ');

/// What the title says after the icon: the daily's date, or the length and
/// the tries. [date] is empty for an ordinary game and for a puzzle from a link;
/// a daily's date is shown as Today shows it (`fri 18 dec`).
String gameTitleText({
  required String date,
  required int length,
  required int tries,
  bool endless = false,
  bool tiles = false,
}) {
  if (date.isNotEmpty) return dailyDateLabel(date);
  if (endless) {
    return tiles
        ? tr.gameTitleTilesEndless(length)
        : tr.gameTitleSizeEndless(length);
  }
  return tiles
      ? tr.gameTitleTiles(length, tries)
      : tr.gameTitleSize(length, tries);
}

/// A button at the right of a game's top bar: an icon and a word, as a phone
/// shows a tooltip only on a long press (#300). Without a [label] it is the
/// icon alone, a 48 dp square, named by [spoken] for a screen reader (#426).
class HeaderButton extends StatelessWidget {
  const HeaderButton({
    super.key,
    required this.icon,
    this.label,
    this.spoken,
    required this.tooltip,
    required this.onTap,
  });
  final String icon, tooltip;
  final String? label;
  final String? spoken;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    final word = label;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        // the icon alone has no text to name it, so it is named here
        label: word == null ? spoken : null,
        child: InkWell(
          borderRadius: BorderRadius.circular(radiusElement),
          onTap: onTap,
          child: word == null
              ? SizedBox(
                  width: 48,
                  height: 48,
                  child: Center(child: TablerIcon(icon, size: 18, color: ink)),
                )
              : SizedBox(
                  height: 48,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TablerIcon(icon, size: 18, color: ink),
                        const SizedBox(width: 6),
                        Text(word, style: TextStyle(fontSize: 13, color: ink)),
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
  Widget build(BuildContext context) {
    // the word only where the title beside it stays whole: 360 dp wide at
    // normal text, wider the bigger the text
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final roomy = MediaQuery.sizeOf(context).width >= 360 + 90 * (scale - 1);
    return HeaderButton(
      key: const ValueKey('header-share'),
      icon: 'link',
      label: roomy ? tr.gameShare : null,
      spoken: tr.gameShareYourGame,
      tooltip: tr.gameShareYourGame,
      onTap: onTap,
    );
  }
}
