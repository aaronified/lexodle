import 'package:flutter/material.dart';

import '../app_log.dart';
import '../l10n/tr.dart';
import '../ladder.dart' show gamesToOpen;
import '../main.dart' show appState;
import '../mode_wheel.dart' show modeIconName;
import '../modes.dart';
import '../ui.dart';

/// The modes step right after the first game: every other mode on one screen
/// (icon, name and its line), with "learn the modes" ([onLearn], the tour) and
/// "skip", which asks first and then calls [onSkip].
class ModesOfferPage extends StatelessWidget {
  const ModesOfferPage({
    super.key,
    required this.onLearn,
    required this.onSkip,
  });

  final VoidCallback onLearn;
  final VoidCallback onSkip;

  /// [n] as a word.
  static String _word(int n) {
    final words = [
      tr.firstrunNumber0,
      tr.firstrunNumber1,
      tr.firstrunNumber2,
      tr.firstrunNumber3,
      tr.firstrunNumber4,
      tr.firstrunNumber5,
      tr.firstrunNumber6,
      tr.firstrunNumber7,
      tr.firstrunNumber8,
      tr.firstrunNumber9,
      tr.firstrunNumber10,
      tr.firstrunNumber11,
      tr.firstrunNumber12,
    ];
    return n >= 0 && n < words.length ? words[n] : '$n';
  }

  /// The modes of the language in play other than classic, in loop order.
  static List<GameMode> _others() => [
    for (final m in GameMode.loopFor(appState.lang))
      if (m != GameMode.classic) m,
  ];

  void _run(VoidCallback f, String tag) {
    try {
      f();
    } catch (e) {
      appLog.w(tag, '${e.runtimeType}');
    }
  }

  Future<void> _askSkip(BuildContext context) async {
    try {
      final sure = await showSkipModesDialog(context);
      if (sure == true) _run(onSkip, 'modes_offer.skip');
    } catch (e) {
      appLog.w('modes_offer.ask', '${e.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final small = MediaQuery.sizeOf(context).height < 700;
    final others = _others();
    final n = others.length + 1;
    final dim = TextStyle(fontSize: 13, height: 1.5, color: c.onSurfaceVariant);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  key: const ValueKey('offer-list'),
                  padding: EdgeInsets.only(top: small ? 12 : 40),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        tr.firstrunBasicsTitle,
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        tr.firstrunOfferIntro(_word(n), _word(n - 1)),
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.7,
                          color: c.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border(top: hairline(c)),
                        ),
                        child: Column(
                          children: [
                            for (final m in others) _row(c, m, small ? 37 : 44),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: TablerIcon(
                              'adjustments-horizontal',
                              size: 22,
                              color: c.onSurface,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(tr.firstrunPickFavourites, style: dim),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 48,
                child: FilledButton(
                  key: const ValueKey('offer-learn'),
                  onPressed: () => _run(onLearn, 'modes_offer.learn'),
                  child: Text(tr.firstrunLearnModes),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 48,
                child: FilledButton.tonal(
                  key: const ValueKey('offer-skip'),
                  onPressed: () => _askSkip(context),
                  child: Text(tr.firstrunSkip),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(ColorScheme c, GameMode m, double height) => ConstrainedBox(
    constraints: BoxConstraints(minHeight: height),
    child: Container(
      key: ValueKey('offer-mode-${m.name}'),
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
      decoration: BoxDecoration(border: Border(bottom: hairline(c))),
      child: Row(
        children: [
          TablerIcon(modeIconName(m), size: 24, color: c.primary),
          const SizedBox(width: 12),
          SizedBox(
            width: 96,
            child: Text(
              m.label,
              maxLines: 2,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              m.sub,
              style: TextStyle(
                fontSize: captionSize,
                color: c.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// "skip the modes?": each mode of the language in play with the game it opens
/// on (ladder.dart), in the order they open. True for "skip anyway"; false or
/// null for "back" or the cross.
Future<bool?> showSkipModesDialog(BuildContext context) {
  final c = Theme.of(context).colorScheme;
  final dim = TextStyle(fontSize: 13, height: 1.6, color: c.onSurfaceVariant);
  final opens = ModesOfferPage._others()
    ..sort((a, b) => gamesToOpen(a).compareTo(gamesToOpen(b)));
  return showHairlineDialog<bool>(
    context,
    title: tr.firstrunSkipTitle,
    actions: [
      // one action that wraps: two long words do not fit a row on a narrow
      // phone
      Flexible(
        child: Wrap(
          alignment: WrapAlignment.end,
          spacing: 4,
          children: [
            Builder(
              builder: (context) => TextButton(
                key: const ValueKey('skip-back'),
                style: TextButton.styleFrom(
                  foregroundColor: c.onSurfaceVariant,
                ),
                onPressed: () => _pop(context, false),
                child: Text(tr.firstrunBack),
              ),
            ),
            Builder(
              builder: (context) => TextButton(
                key: const ValueKey('skip-anyway'),
                onPressed: () => _pop(context, true),
                child: Text(tr.firstrunSkipAnyway),
              ),
            ),
          ],
        ),
      ),
    ],
    children: [
      Text(tr.firstrunOpenOneByOne, style: dim),
      const SizedBox(height: 4),
      for (final (i, m) in opens.indexed)
        ConstrainedBox(
          key: ValueKey('skip-opens-${m.name}'),
          constraints: const BoxConstraints(minHeight: 28),
          child: Row(
            children: [
              SizedBox(
                width: 62,
                child: Text(
                  i == 0
                      ? tr.firstrunGamesCount(gamesToOpen(m))
                      : '${gamesToOpen(m)}',
                  style: TextStyle(
                    fontSize: captionSize,
                    color: c.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              TablerIcon(modeIconName(m), size: 18, color: c.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  m.label,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      const SizedBox(height: 8),
      Text(tr.firstrunSkipCards, style: dim),
    ],
  );
}

void _pop(BuildContext context, bool value) {
  try {
    Navigator.pop(context, value);
  } catch (e) {
    appLog.w('modes_offer.dialog', '${e.runtimeType}');
  }
}
