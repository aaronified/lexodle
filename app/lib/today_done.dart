import 'package:flutter/material.dart';

import 'tonal.dart';
import 'ui.dart';
import 'word_peek.dart';
import 'l10n/tr.dart';

/// Shown on top of the today screen once every daily is finished: today's
/// words, a missed one in red, each opening to its first meaning, and when the
/// next dailies open.
class AllDoneCard extends StatefulWidget {
  const AllDoneCard({
    super.key,
    required this.lang,
    required this.words,
    required this.nextIn,
  });
  final String lang;

  /// Each word with whether it was missed.
  final List<(String, bool)> words;

  /// The time left, as "7h 12m".
  final String nextIn;

  @override
  State<AllDoneCard> createState() => _AllDoneCardState();
}

class _AllDoneCardState extends State<AllDoneCard> {
  String? _picked;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final tones = tonesOf(context);
    final dim = c.onSurface.withValues(alpha: dimAlpha);
    final small = TextStyle(fontSize: captionSize, color: dim);
    final picked = widget.words.any((w) => w.$1 == _picked) ? _picked : null;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radiusContainer),
        border: Border.all(color: tones.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr.homeAllDoneToday,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: c.primary,
            ),
          ),
          if (widget.words.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(tr.homeTodaysWords, style: small),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (word, missed) in widget.words)
                  Semantics(
                    button: true,
                    selected: word == picked,
                    label: missed ? '$word, ${tr.homeMissed}' : word,
                    excludeSemantics: true,
                    child: InkWell(
                      key: ValueKey('done-word-$word'),
                      borderRadius: BorderRadius.circular(radiusElement),
                      onTap: () => setState(
                        () => _picked = word == picked ? null : word,
                      ),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 36),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(radiusElement),
                          color: word == picked ? tones.s1 : null,
                          border: Border.all(
                            color: word == picked ? c.primary : tones.line,
                          ),
                        ),
                        child: Text(
                          word,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: missed ? heartColor(c) : c.secondary,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if (picked != null) ...[
            const SizedBox(height: 10),
            Divider(height: 1, color: tones.line),
            const SizedBox(height: 8),
            WordPeek(lang: widget.lang, word: picked),
          ],
          const SizedBox(height: 12),
          Text(
            tr.homeAllDone(widget.nextIn),
            key: const ValueKey('today-all-done'),
            style: small,
          ),
        ],
      ),
    );
  }
}
