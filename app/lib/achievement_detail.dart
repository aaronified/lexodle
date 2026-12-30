import 'package:flutter/material.dart';

import 'achievement_text.dart';
import 'l10n/tr.dart';
import 'main.dart' show socialStats;
import 'routes.dart';
import 'stats.dart' show MedalShare;
import 'stats_ui.dart' show FriendsAndShare;
import 'store.dart';
import 'ui.dart';

/// The popup of one achievement: every level of it, with its medal, what it
/// asks, and the day it was earned. Opened from the achievements list and from
/// an earned row of the game summary. [have] says who else has each level.
void showAchievementDetail(
  BuildContext context,
  Achievement a,
  AchState st, {
  MedalShare? have,
}) {
  final c = Theme.of(context).colorScheme;
  final done = st.times.clamp(0, a.count);
  final ghost = c.onSurface.withValues(alpha: .22);
  showHairlineDialog<void>(
    context,
    title: a.family,
    children: [
      for (var i = 0; i < a.count; i++)
        Padding(
          key: ValueKey('detail-${a.id}-$i'),
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TablerIcon(
                a.atLevel(i).icon,
                size: 32,
                color: i < done ? medalColor(c, a.levels[i].medal) : ghost,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // the dialog's title is the name: a row is its medal
                    Text(
                      a.levels[i].medal.label,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: medalColor(c, a.levels[i].medal),
                      ),
                    ),
                    Text(
                      a.atLevel(i).description,
                      style: const TextStyle(
                        fontSize: captionSize,
                        height: 1.4,
                      ),
                    ),
                    if (i < done && i < st.dates.length) Caption(st.dates[i]),
                    if (have != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: FriendsAndShare(
                          key: ValueKey('have-${a.id}-$i'),
                          friends: socialStats.hasFriends
                              ? have.friends(a.id, i)
                              : null,
                          share: have.share(a.id, i),
                          what: tr.statsHave,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      if (a.metric == 'mastered')
        TextButton(
          onPressed: () {
            Navigator.pop(context);
            Navigator.pushNamed(context, Routes.mastery);
          },
          child: Text(tr.achByLanguage),
        ),
    ],
  );
}
