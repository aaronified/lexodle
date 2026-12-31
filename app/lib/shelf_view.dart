import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'main.dart';
import 'saved_words.dart';
import 'shelf.dart';
import 'tonal.dart';
import 'ui.dart';
import 'word_peek.dart';
import 'l10n/tr.dart';

/// The collected or the saved words as book spines on shelves, a month to a
/// shelf, newest first, as a lazy sliver. A tap pulls a word out, with its
/// meaning under its shelf. A bookmarked word has a ribbon among the collected
/// ones; among the saved ones, which all are, none has.
class ShelfSliver extends StatefulWidget {
  const ShelfSliver({
    super.key,
    required this.shelves,
    required this.monthName,
    required this.langOf,
    required this.wordOf,
    this.savedOf,
    this.onOpen,
  });

  final List<(DateTime?, List<String>)> shelves;
  final String Function(DateTime? month) monthName;
  final String Function(String key) langOf;
  final String Function(String key) wordOf;

  /// On the shelves of the saved words: the saved word of a key, shown with all
  /// its list row has, and what opens its page.
  final SavedWord? Function(String key)? savedOf;
  final ValueChanged<SavedWord>? onOpen;

  @override
  State<ShelfSliver> createState() => _ShelfSliverState();
}

class _ShelfSliverState extends State<ShelfSliver> {
  String? _open;

  static const _gap = 3.0;

  static const _letters = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.bold,
    letterSpacing: 2,
  );

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
    builder: (context, box) {
      // wide enough for a line of the letters at the text size in use
      final width = math.max(
        34.0,
        MediaQuery.textScalerOf(context).scale(16) * 1.4 + 6,
      );
      final perRow = math.max(
        1,
        ((box.crossAxisExtent + _gap) / (width + _gap)).floor(),
      );
      // a header, then rows of spines
      final items = <Object>[];
      for (final (month, keys) in widget.shelves) {
        items.add((month, keys.length));
        for (var i = 0; i < keys.length; i += perRow) {
          items.add(keys.sublist(i, math.min(i + perRow, keys.length)));
        }
      }
      return SliverList.builder(
        itemCount: items.length,
        itemBuilder: (context, i) {
          final item = items[i];
          if (item is (DateTime?, int)) return _header(context, item);
          return _shelf(context, item as List<String>, width);
        },
      );
    },
  );

  Widget _header(BuildContext context, (DateTime?, int) h) {
    final style = TextStyle(
      fontSize: captionSize,
      letterSpacing: 2,
      color: Theme.of(context).colorScheme.onSurface
          .withValues(alpha: dimAlpha),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 6, 2, 0),
      child: Row(
        children: [
          Expanded(child: Text(widget.monthName(h.$1), style: style)),
          Text('${h.$2}', style: style),
        ],
      ),
    );
  }

  Widget _shelf(BuildContext context, List<String> keys, double width) {
    final open = _open;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: tonesOf(context).line, width: 2),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (i, k) in keys.indexed)
                Padding(
                  padding: EdgeInsets.only(left: i == 0 ? 0 : _gap, top: 8),
                  child: _spine(context, k, width),
                ),
            ],
          ),
        ),
        if (open != null && keys.contains(open))
          Container(
            key: const ValueKey('shelf-opened'),
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radiusElement),
              border: Border.all(color: tonesOf(context).line),
            ),
            child: WordPeek(
              lang: widget.langOf(open),
              word: widget.wordOf(open),
              showWord: true,
              saved: widget.savedOf?.call(open),
              onOpen: widget.onOpen,
            ),
          ),
      ],
    );
  }

  Widget _spine(BuildContext context, String key, double width) {
    final c = Theme.of(context).colorScheme;
    final tones = tonesOf(context);
    final word = widget.wordOf(key);
    final saved =
        widget.savedOf == null &&
        appState.isWordSaved(widget.langOf(key), word);
    final on = _open == key;
    final shade = (word.codeUnitAt(0) + word.length) % 3;
    final fill = [tones.s1, tones.s2, c.secondaryContainer][shade];
    final ink = saved
        ? c.primary
        : shade == 2
        ? c.onSecondaryContainer
        : c.onSurface;
    // heights differ by the word, never too short for its letters
    final height = math.max(
      96.0 + (word.codeUnitAt(word.length > 1 ? 1 : 0) * 7) % 22,
      lineWidth(context, word, _letters) + 2.0 * word.length + 34,
    );
    void toggle() => setState(() => _open = on ? null : key);
    return Semantics(
      button: true,
      selected: on,
      label: word,
      excludeSemantics: true,
      // the semantics of the detector are left out, its tap among them
      onTap: toggle,
      child: GestureDetector(
        key: ValueKey('shelf-spine-$key'),
        onTap: toggle,
        child: Transform.translate(
          offset: Offset(0, on ? -6 : 0),
          child: Container(
            width: width,
            height: height,
            decoration: BoxDecoration(
              color: fill,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(4),
              ),
              border: Border.all(color: on ? c.primary : tones.line),
            ),
            child: Column(
              children: [
                SizedBox(
                  height: 14,
                  child: saved
                      ? Align(
                          alignment: Alignment.topCenter,
                          child: TablerIcon(
                            'bookmark-filled',
                            key: ValueKey('shelf-ribbon-$key'),
                            size: 14,
                            color: c.primary,
                          ),
                        )
                      : null,
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: RotatedBox(
                          quarterTurns: 3,
                          child: Text(
                            word,
                            maxLines: 1,
                            softWrap: false,
                            style: _letters.copyWith(color: ink),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The mode filter of the shelves: "all" and one chip for each mode, in a row
/// that scrolls sideways.
class ShelfModeChips<T> extends StatelessWidget {
  const ShelfModeChips({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelected,
  });

  /// Value, icon name and label.
  final List<(T, String, String)> items;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      key: const ValueKey('shelf-modes'),
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (value, icon, label) in items)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Semantics(
                button: true,
                selected: value == selected,
                child: InkWell(
                  key: ValueKey('shelf-mode-$icon'),
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => onSelected(value),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 36),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      color: value == selected
                          ? c.secondaryContainer
                          : tonesOf(context).s1,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TablerIcon(
                          icon,
                          size: 14,
                          color: value == selected
                              ? c.onSecondaryContainer
                              : c.onSurface,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          label,
                          style: TextStyle(
                            fontSize: captionSize,
                            fontWeight: value == selected
                                ? FontWeight.bold
                                : null,
                            color: value == selected
                                ? c.onSecondaryContainer
                                : c.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// "october 2026", or the line for the words with no date.
String shelfMonthName(DateTime? m) {
  if (m == null) return tr.homeShelfUndated;
  final names = [
    tr.homeMonth1,
    tr.homeMonth2,
    tr.homeMonth3,
    tr.homeMonth4,
    tr.homeMonth5,
    tr.homeMonth6,
    tr.homeMonth7,
    tr.homeMonth8,
    tr.homeMonth9,
    tr.homeMonth10,
    tr.homeMonth11,
    tr.homeMonth12,
  ];
  return '${names[m.month - 1]} ${m.year}';
}

/// The shelves of [keys], filtered by [mode] (null: every mode).
List<(DateTime?, List<String>)> shelvesFor(
  List<String> keys,
  Map<String, ShelfSlot> slots,
  String Function(String key) slotKey,
  Object? mode,
) => shelvesOf([
  for (final k in keys)
    if (mode == null || slots[slotKey(k)]?.mode == mode) k,
], (k) => slots[slotKey(k)]);
