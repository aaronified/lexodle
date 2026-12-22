import 'package:flutter/material.dart';

import 'save_word_button.dart';
import 'ui.dart';
import 'word_info.dart';
import 'words.dart';
import 'l10n/tr.dart';

/// One answer of a quartet or a relay race on its end sheet: a word row the
/// full width of the panel, its board named before the word ("board 2 · "),
/// the word green when it was solved and red when it was missed, the bookmark
/// in sight at the right, and the chevron at the end that opens the word's
/// entry under the row.
class EndWordRow extends StatefulWidget {
  const EndWordRow({
    super.key,
    required this.word,
    required this.language,
    required this.prefix,
    required this.solved,
    this.saveable = false,
  });
  final String word;
  final Language language;

  /// The board's name and a dot, before the word ("board 2 · ", "word 2 · ").
  final String prefix;

  /// Whether the board was solved: green if so, red if missed.
  final bool solved;

  /// Whether the bookmark that saves the word shows (the step of my words).
  final bool saveable;

  @override
  State<EndWordRow> createState() => _EndWordRowState();
}

class _EndWordRowState extends State<EndWordRow> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 48,
          child: Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: widget.prefix,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.normal,
                          color: c.onSurface.withValues(alpha: dimAlpha),
                        ),
                      ),
                      TextSpan(
                        text: widget.word,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: widget.solved ? c.secondary : c.error,
                        ),
                      ),
                    ],
                  ),
                  key: ValueKey('end-word-${widget.word}'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (widget.saveable)
                SaveWordButton(word: widget.word, language: widget.language),
              IconButton(
                key: ValueKey('end-word-open-${widget.word}'),
                tooltip: _open ? tr.sharedEntryHide : tr.sharedEntryShow,
                icon: TablerIcon(
                  _open ? 'chevron-up' : 'chevron-down',
                  size: 24,
                  color: c.onSurfaceVariant,
                ),
                onPressed: () => setState(() => _open = !_open),
              ),
            ],
          ),
        ),
        if (_open)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: WordInfoView(word: widget.word, language: widget.language),
          ),
      ],
    );
  }
}
