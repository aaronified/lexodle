import 'package:flutter/material.dart';

import 'app_log.dart';
import 'main.dart';
import 'store.dart';
import 'tonal.dart';
import 'ui.dart';
import 'ui_kit.dart';
import 'l10n/tr.dart';

/// The next trophy of the achievement [id] for a count of [n]: the first level
/// whose target is above [n] (the "every word" level has no number, so it is
/// not one). Null when every level is earned or the achievement is not found.
int? nextTrophy(String id, int n) {
  try {
    for (final a in achievements) {
      if (a.id != id) continue;
      for (var i = 0; i < a.levels.length; i++) {
        final t = a.levels[i].target;
        if (t >= allWords) continue;
        if (t > n) return t;
      }
    }
  } catch (e) {
    appLog.w('words', 'could not find the next trophy: ${e.runtimeType}');
  }
  return null;
}

/// The goal card at the end of the words page: the count, a line on it, the
/// next trophy and a bar towards it. [list] is `saved` or `collected`; the
/// close icon hides it for this target only.
class WordsBanner extends StatelessWidget {
  const WordsBanner({
    super.key,
    required this.list,
    required this.n,
    required this.target,
  });

  final String list;
  final int n;
  final int target;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final tones = tonesOf(context);
    final saved = list == 'saved';
    final line = saved
        ? tr.sharedWordsChosenLine(target)
        : tr.sharedWordsWonLine(target);
    final dim = c.onSurface.withValues(alpha: dimAlpha);
    return TonalCard(
      key: ValueKey('words-banner-$list'),
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  saved
                      ? tr.sharedWordsBannerSaved(n)
                      : tr.sharedWordsBannerCollected(n),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              SizedBox(
                width: 48,
                height: 48,
                child: IconButton(
                  key: const ValueKey('words-banner-dismiss'),
                  tooltip: tr.sharedDismiss,
                  padding: EdgeInsets.zero,
                  onPressed: () {
                    try {
                      appState.dismissWordBanner(list, target);
                    } catch (e) {
                      appLog.w('words', 'could not dismiss: ${e.runtimeType}');
                    }
                  },
                  icon: Icon(Icons.close, size: 18, color: c.onSurface),
                ),
              ),
            ],
          ),
          Text(
            line,
            style: TextStyle(fontSize: captionSize, color: dim),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: (n / target).clamp(0.0, 1.0),
              minHeight: 6,
              color: c.primary,
              backgroundColor: tones.s3,
            ),
          ),
        ],
      ),
    );
  }
}
