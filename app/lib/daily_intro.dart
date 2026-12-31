import 'package:flutter/material.dart';

import 'app_log.dart';
import 'daily.dart';
import 'main.dart';
import 'modes.dart';
import 'ui.dart';
import 'ui_kit.dart';
import 'l10n/tr.dart';

/// The line about the tries (or hearts) of a daily in [mode], true for each
/// mode from the daily's own rules.
String dailyIntroTries(GameMode mode) {
  switch (mode) {
    case GameMode.lockdown:
      return tr.homeIntroTriesHearts(lockdownTries, dailyHearts);
    case GameMode.liar:
    case GameMode.rescue:
      return tr.liarIntro;
    case GameMode.blitz:
      return tr.blitzIntro;
    default:
      return tr.homeIntroTries(dailyTriesOf(mode));
  }
}

/// Shows the one-time introduction the first time any daily is opened, then
/// never again. Does nothing for a player who has seen it. Typing is never
/// blocked: it is a sheet, dismissed by "got it" or a tap outside. [onClosed]
/// runs when it is gone (to hand the keyboard back to the game).
Future<void> maybeShowDailyIntro(
  BuildContext context,
  GameMode mode, {
  VoidCallback? onClosed,
}) async {
  try {
    if (appState.dailyIntroSeen || !context.mounted) return;
    appState.markDailyIntroSeen();
    // a long language with large text needs the height, and then scrolls
    await showAppSheet<void>(context, builder: (_) => _DailyIntro(mode: mode));
    onClosed?.call();
  } catch (e) {
    appLog.w('daily', 'could not show the intro: ${e.runtimeType}');
  }
}

class _DailyIntro extends StatelessWidget {
  const _DailyIntro({required this.mode});
  final GameMode mode;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final lines = [
      tr.homeIntroSame,
      tr.homeIntroChange(dailyChangeTime()),
      dailyIntroTries(mode),
      tr.homeIntroLogged,
    ];
    return SafeArea(
      child: Column(
        key: const ValueKey('daily-intro'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(title: Text(tr.homeFirstDaily)),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(pageMargin, 0, pageMargin, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final l in lines)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        l,
                        style: const TextStyle(fontSize: 14, height: 1.5),
                      ),
                    ),
                  const SizedBox(height: 6),
                  Text(
                    tr.homeIntroPractise,
                    style: TextStyle(
                      fontSize: captionSize,
                      height: 1.5,
                      color: c.onSurface.withValues(alpha: dimAlpha),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    key: const ValueKey('daily-intro-ok'),
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(tr.gameGotIt),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
