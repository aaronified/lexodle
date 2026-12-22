import 'package:flutter/material.dart';

import 'routes.dart';
import 'store.dart';
import 'ui.dart';

/// The popup of one achievement: every level of it, with its medal, what it
/// asks, and the day it was earned. Opened from the achievements list and from
/// an earned row of the game summary.
void showAchievementDetail(BuildContext context, Achievement a, AchState st) {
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
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            a.levels[i].name,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          a.levels[i].medal.name,
                          style: TextStyle(
                            fontSize: captionSize,
                            color: medalColor(c, a.levels[i].medal),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      a.atLevel(i).description,
                      style: const TextStyle(
                        fontSize: captionSize,
                        height: 1.4,
                      ),
                    ),
                    if (i < done && i < st.dates.length) Caption(st.dates[i]),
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
          child: const Text('language by language'),
        ),
    ],
  );
}
