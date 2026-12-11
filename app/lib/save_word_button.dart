import 'package:flutter/material.dart';

import 'app_log.dart';
import 'main.dart';
import 'store.dart' show topLevels;
import 'ui.dart';
import 'root_meaning.dart';
import 'wiktionary.dart';
import 'words.dart';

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

  Future<void> _tap() async {
    if (_pending) return;
    final code = widget.language.code;
    final word = widget.word;
    try {
      if (appState.isWordSaved(code, word)) {
        appState.unsaveWord(code, word);
        _snack('removed from my words');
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
      _snack(
        earned.isEmpty
            ? 'saved to my words'
            : 'saved to my words · ${earned.map((a) => a.title).join(', ')}',
      );
    } catch (e) {
      appLog.w('saveword', 'could not save a word: ${e.runtimeType}');
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.compact) {
      final saved = appState.isWordSaved(widget.language.code, widget.word);
      return Semantics(
        button: true,
        label: saved ? 'remove from my words' : 'save to my words',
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
          tooltip: saved ? 'remove from my words' : 'save to my words',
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
