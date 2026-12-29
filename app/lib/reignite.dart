import 'package:flutter/material.dart';

import 'app_log.dart';
import 'daily.dart';
import 'lex_widgets.dart';
import 'main.dart';
import 'modes.dart';
import 'ui.dart';
import 'ui_kit.dart';
import 'l10n/tr.dart';

/// Before today's daily of [mode] starts (the one of [date]), asks whether to
/// reignite a streak broken by missed days (issue #473), when there is one to
/// ask about. Cancel, the cross, back and a tap outside all turn it down until
/// a streak fails again. [onClosed] runs when the sheet is gone.
Future<void> maybeShowReignite(
  BuildContext context,
  GameMode mode,
  String date, {
  VoidCallback? onClosed,
}) async {
  try {
    final lang = appState.lang;
    if (!context.mounted || date != dailyDate()) return;
    final offer = appState.reigniteOffer(lang, mode);
    if (offer == null) return;
    final yes = await showAppSheet<bool>(
      context,
      builder: (_) => _Reignite(mode: mode, offer: offer),
    );
    if (yes == true) {
      // the day turned while the sheet was up: the missed days are not the
      // ones asked about, so nothing is taken
      if (date == dailyDate()) appState.reignite(lang, mode);
    } else {
      appState.declineReignite(lang, mode);
    }
    onClosed?.call();
  } catch (e) {
    appLog.w('reignite', 'could not ask: ${e.runtimeType}');
  }
}

class _Reignite extends StatelessWidget {
  const _Reignite({required this.mode, required this.offer});
  final GameMode mode;
  final ReigniteOffer offer;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final n = offer.days.length;
    final streak = offer.streak;
    final name = mode.label.toLowerCase();
    final missed = n == 1
        ? tr.homeReigniteMissedOne(
            name,
            streak,
            dailyDateLabel(offer.days.first),
          )
        : tr.homeReigniteMissedMany(
            name,
            streak,
            n,
            dailyDateLabel(offer.days.first),
            dailyDateLabel(offer.days.last),
          );
    final what = n == 1
        ? tr.homeReigniteOfferOne(reignitePrice, streak)
        : tr.homeReigniteOfferMany(reignitePrice, streak);
    return SheetFrame(
      title: tr.homeReigniteTitle,
      closeKey: const ValueKey('reignite-close'),
      child: Column(
        key: const ValueKey('reignite-sheet'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(missed),
          const SizedBox(height: 12),
          Text(what),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              LexChip(appState.lex.balance),
              Text(
                tr.homeReigniteAfter(appState.lex.balance - reignitePrice),
                style: TextStyle(
                  color: c.onSurface.withValues(alpha: dimAlpha),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          FilledButton(
            key: const ValueKey('reignite-yes'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              tr.homeReigniteDo(reignitePrice),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            key: const ValueKey('reignite-no'),
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr.homeReigniteCancel, textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }
}
