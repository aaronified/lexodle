import 'package:flutter/material.dart';

import 'app_log.dart';
import 'main.dart';
import 'packs.dart' show isAfterDark;
import 'sounds.dart';
import 'store.dart' show topLevels;
import 'ui.dart';
import 'root_meaning.dart';
import 'wiktionary.dart';
import 'words.dart';
import 'l10n/tr.dart';

/// The bookmark on an end screen: saves the answer word to the personal
/// dictionary with its Wiktionary entry, or removes it again.
class SaveWordButton extends StatefulWidget {
  const SaveWordButton({
    super.key,
    required this.word,
    required this.language,
    this.compact = false,
  });
  final String word;
  final Language language;

  /// For a list of many: a light bookmark with no tooltip and no listener of its
  /// own (the list rebuilds its rows when the saved words change), so a long
  /// list scrolls smoothly. The bookmark of an end screen is the full button.
  final bool compact;

  @override
  State<SaveWordButton> createState() => _SaveWordButtonState();
}

class _SaveWordButtonState extends State<SaveWordButton> {
  bool _pending = false;

  void _snack(String text) {
    try {
      showToast(context, text);
    } catch (e) {
      appLog.w('saveword', 'could not show a message: ${e.runtimeType}');
    }
  }

  /// Asks before a word with a note of the player's is removed: the note goes
  /// with it. False (keep it) when the question could not be shown.
  Future<bool> _confirmRemove() async {
    try {
      final yes = await showHairlineDialog<bool>(
        context,
        title: tr.homeRemoveAsk,
        children: [Text(tr.homeNoteGoes)],
        actions: [
          OutlinedButton(
            key: const ValueKey('save-word-remove-yes'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr.homeRemoveIt),
          ),
          OutlinedButton(
            key: const ValueKey('save-word-remove-no'),
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr.homeKeepIt),
          ),
        ],
      );
      return yes == true;
    } catch (e) {
      appLog.w('saveword', 'could not ask before removing: ${e.runtimeType}');
      return false;
    }
  }

  Future<void> _tap() async {
    if (_pending) return;
    final code = widget.language.code;
    final word = widget.word;
    try {
      if (appState.isWordSaved(code, word)) {
        final note = appState.savedWords.find(code, word)?.note ?? '';
        if (note.trim().isNotEmpty && !await _confirmRemove()) return;
        appState.unsaveWord(code, word);
        _snack(tr.homeRemovedWord);
        return;
      }
    } catch (e) {
      appLog.w('saveword', 'could not remove a saved word: ${e.runtimeType}');
      return;
    }
    setState(() => _pending = true);
    try {
      WordInfo? info;
      try {
        info = await Wiktionary.shared
            .lookup(word, code, widget.language.wikt)
            .timeout(const Duration(seconds: 12));
      } catch (e) {
        appLog.w(
          'saveword',
          'lookup failed, saving without its entry: ${e.runtimeType}',
        );
        info = null;
      }
      if (info != null && info.isEmpty) info = null;
      // a form of another word ("plural of gove") keeps the root's entry too
      if (info != null) info = await withRoots(info, word, widget.language);
      final earned = topLevels(appState.saveWord(code, word, info));
      if (!mounted) return;
      // what saving earned (the keeper's levels, say) is told with it
      if (earned.isNotEmpty) Sounds.earned();
      _snack(
        earned.isEmpty
            ? tr.homeSavedWord
            : tr.homeSavedWordEarned(earned.map((a) => a.title).join(', ')),
      );
    } catch (e) {
      appLog.w('saveword', 'could not save a word: ${e.runtimeType}');
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (isAfterDark(widget.word, widget.language.code)) {
      return const SizedBox.shrink();
    }
    if (widget.compact) {
      final saved = appState.isWordSaved(widget.language.code, widget.word);
      return Semantics(
        button: true,
        label: saved ? tr.homeRemoveWord : tr.homeSaveWord,
        excludeSemantics: true,
        child: InkResponse(
          key: const ValueKey('save-word'),
          onTap: _tap,
          radius: 22,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: TablerIcon(
                saved ? 'bookmark-filled' : 'bookmark',
                size: 24,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
        ),
      );
    }
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final saved = appState.isWordSaved(widget.language.code, widget.word);
        return IconButton(
          key: const ValueKey('save-word'),
          tooltip: saved ? tr.homeRemoveWord : tr.homeSaveWord,
          icon: TablerIcon(
            saved ? 'bookmark-filled' : 'bookmark',
            size: 24,
            color: Theme.of(context).colorScheme.primary,
          ),
          onPressed: _tap,
        );
      },
    );
  }
}
