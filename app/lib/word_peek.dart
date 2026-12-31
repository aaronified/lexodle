import 'package:flutter/material.dart';

import 'app_log.dart';
import 'collection.dart';
import 'main.dart';
import 'routes.dart';
import 'save_word_button.dart';
import 'saved_words.dart';
import 'ui.dart';
import 'wiktionary.dart';
import 'words.dart';
import 'l10n/tr.dart';

/// A look at one word in place: its part of speech and first meaning, the
/// bookmark and the way to the full entry. A saved copy is read first, else
/// Wiktionary is asked.
class WordPeek extends StatefulWidget {
  const WordPeek({
    super.key,
    required this.lang,
    required this.word,
    this.showWord = false,
    this.saved,
    this.onOpen,
  });
  final String lang;
  final String word;

  /// Whether the word leads the block (when it is not marked already).
  final bool showWord;

  /// The saved word this is a look at, for its pronunciation, its note and the
  /// day it was saved, and what opens its page; null for any other word.
  final SavedWord? saved;
  final ValueChanged<SavedWord>? onOpen;

  @override
  State<WordPeek> createState() => _WordPeekState();
}

class _WordPeekState extends State<WordPeek> {
  /// The word's language once known: the bookmark needs no connection.
  Language? _language;
  late Future<WordInfo?> _future = _lookup();

  @override
  void didUpdateWidget(WordPeek old) {
    super.didUpdateWidget(old);
    if (old.lang != widget.lang || old.word != widget.word) {
      _language = null;
      _future = _lookup();
    }
  }

  /// The entry; null when there is none or the language cannot be had. A
  /// failed lookup is an error of the future.
  Future<WordInfo?> _lookup() async {
    final lang = widget.lang, word = widget.word;
    try {
      final langs = WordBank.loadedLanguages ?? await WordBank.languages();
      final language = langs.where((l) => l.code == lang).firstOrNull;
      if (language == null) return null;
      if (mounted && lang == widget.lang && word == widget.word) {
        _language = language;
      }
      final kept = appState.savedWords.find(lang, word)?.info;
      if (kept != null && !kept.isEmpty) return kept;
      return await Wiktionary.shared.lookup(word, lang, language.wikt);
    } catch (e) {
      appLog.w('peek', 'could not look a word up: ${e.runtimeType}');
      rethrow;
    }
  }

  void _openEntry() {
    try {
      if (widget.saved case final saved? when widget.onOpen != null) {
        widget.onOpen!(saved);
        return;
      }
      Navigator.pushNamed(
        context,
        Routes.collected,
        arguments: CollectedRef(
          widget.lang,
          widget.word,
          collected: appState.collection.contains(widget.lang, widget.word),
        ),
      );
    } catch (e) {
      appLog.w('peek', 'could not open the entry: ${e.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final dim = c.onSurface.withValues(alpha: dimAlpha);
    return FutureBuilder<WordInfo?>(
      future: _future,
      builder: (context, snap) {
        final done = snap.connectionState == ConnectionState.done;
        final language = _language;
        final block = done
            ? snap.data?.blocks.where((b) => b.senses.isNotEmpty).firstOrNull
            : null;
        final Widget body;
        if (!done) {
          body = Caption(tr.homeLookingUpWiktionary);
        } else if (snap.hasError) {
          body = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Caption(tr.homeNoWiktionary),
              TextButton(
                key: const ValueKey('peek-retry'),
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: () => setState(() {
                  _future = _lookup();
                }),
                child: Text(tr.homeRetryLookup),
              ),
            ],
          );
        } else if (block == null) {
          body = Caption(tr.homeNoWiktionaryEntry);
        } else {
          body = Text(
            block.senses.first.text,
            style: const TextStyle(fontSize: 14, height: 1.45),
          );
        }
        final saved = widget.saved;
        final under = [
          if (block != null) block.pos.toLowerCase(),
          ?saved?.info?.ipa.firstOrNull,
        ].join(' · ');
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (widget.showWord)
                        Text(
                          widget.word,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: c.primary,
                          ),
                        ),
                      if (under.isNotEmpty)
                        Text(
                          under,
                          style: TextStyle(fontSize: captionSize, color: dim),
                        ),
                    ],
                  ),
                ),
                if (language != null)
                  ListenableBuilder(
                    listenable: appState,
                    builder: (context, _) => SaveWordButton(
                      key: ValueKey('peek-save-${widget.word}'),
                      word: widget.word,
                      language: language,
                      compact: true,
                    ),
                  ),
              ],
            ),
            body,
            if (saved != null) SavedWordFoot(saved, wholeNote: true),
            InkWell(
              key: const ValueKey('peek-open'),
              onTap: _openEntry,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(
                  tr.homeOpenEntry,
                  style: TextStyle(fontSize: captionSize, color: c.primary),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// What the player's own copy of a word adds under its meaning, in the list of
/// saved words and on their shelves: the note, then the language and the day it
/// was saved. The note is one line, unless [wholeNote].
class SavedWordFoot extends StatelessWidget {
  const SavedWordFoot(this.word, {super.key, this.wholeNote = false});
  final SavedWord word;
  final bool wholeNote;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (word.note.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            '✎ ${word.note}',
            key: ValueKey('word-note-${word.lang}-${word.word}'),
            maxLines: wholeNote ? null : 1,
            overflow: wholeNote ? null : TextOverflow.ellipsis,
            softWrap: wholeNote,
            style: TextStyle(fontSize: captionSize, color: c.primary),
          ),
        ],
        const SizedBox(height: 6),
        Row(
          children: [
            languageBadge(word.lang, size: 12),
            const SizedBox(width: 8),
            Text(
              word.date,
              style: TextStyle(
                fontSize: captionSize,
                color: c.onSurface.withValues(alpha: dimAlpha),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
