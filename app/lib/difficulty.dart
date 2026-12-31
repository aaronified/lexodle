import 'package:flutter/material.dart';

import 'tonal.dart';
import 'ui.dart';
import 'l10n/tr.dart';

/// The difficulty has two dimensions. Tries run from easy to brutal, and the
/// word length from longest (the easiest: a long word gives more away in every
/// guess) to shortest.
const triesLevels = <(String name, int tries)>[
  ('easy', 8),
  ('normal', 6),
  ('hard', 4),
  ('brutal', 3),
];

const _labelWidth = 84.0;

String _thousands(int n) => n.toString().replaceAllMapped(
  RegExp(r'(\d)(?=(\d{3})+$)'),
  (m) => '${m[1]}${tr.homeThousands}',
);

/// A level's name as shown; the name in the lists is the fixed one.
String _levelName(String name) => switch (name) {
  'easy' => tr.gameEasy,
  'normal' => tr.gameNormal,
  'hard' => tr.gameHard,
  'brutal' => tr.gameBrutal,
  'sudden death' => tr.gameSuddenDeath,
  'endless' => tr.homeEndless,
  _ => name,
};

/// A matrix to choose the difficulty from: tries across (easy to brutal), word
/// length down (longest, the easiest, first). The colour of a cell runs from
/// blue at the easy corner to pink at the hard one, from the tonal ramps.
class DifficultyMatrix extends StatelessWidget {
  const DifficultyMatrix({
    super.key,
    required this.tries,
    required this.length,
    required this.lengths,
    required this.available,
    required this.onChanged,
    this.levels = triesLevels,
    this.unit = ('try', 'tries'),
    this.extra = '',
    this.noun = 'words',
    this.nounOne = 'word',
    this.lengthUnit = 'letters',
    this.compact = false,
    this.cellHeight,
    this.tooFew,
  });

  /// Why a length cannot be played (it has too few words), or null when it can.
  /// Its row is dim, and can still be chosen to read why.
  final String? Function(int length)? tooFew;

  /// The height of a cell, when not the usual (46, or 26 when [compact]): the
  /// game modes sheet takes 22, so it fits one screen in every mode (#379).
  final double? cellHeight;

  /// Shorter cells, the unit once in the top-left corner (the head of each
  /// level is its number), and a summary without what the grid already
  /// shows, for a page that has to fit one screen.
  final bool compact;

  /// What the length counts: letters, or the tiles of an equation.
  final String lengthUnit;

  /// The chosen level: the tries, or in lockdown the hearts.
  final int tries;

  /// The levels across, easiest first, and what they count (singular, plural).
  final List<(String name, int value)> levels;
  final (String, String) unit;

  /// Added to the summary, after the level: what else is fixed ("6 tries").
  final String extra;

  /// What the length has: words, or place names.
  final String noun;
  final String nounOne;
  final int length;

  /// The word lengths the language has.
  final List<int> lengths;

  /// Words the language has at the chosen length (null when not known).
  final int? available;
  final void Function(int tries, int length) onChanged;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    // longest first: the easiest row is at the top, the colour follows
    final rows = [...lengths]..sort((a, b) => b.compareTo(a));
    final cols = levels.length;
    final hearts = unit.$1 == 'heart';
    String counted(int n) => n == 0
        ? tr.homeNoLimit
        : hearts
        ? tr.homeHearts(n)
        : tr.homeTries(n);
    String sized(int n) =>
        lengthUnit == 'tiles' ? tr.homeTiles(n) : tr.homeLetters(n);
    // the level nearest to the chosen tries (a tie goes to the fewer), as an
    // equation game kept with 6 tries shows as normal
    var selCol = 0;
    for (var i = 1; i < cols; i++) {
      final d = (levels[i].$2 - tries).abs(),
          best = (levels[selCol].$2 - tries).abs();
      if (d < best || (d == best && levels[i].$2 < levels[selCol].$2)) {
        selCol = i;
      }
    }
    final selRow = rows.indexOf(length).clamp(0, rows.length - 1);
    final span = (rows.length - 1 + cols - 1).clamp(1, 100);
    Color colorAt(int r, int col) =>
        Color.lerp(Tonal.blue(60), Tonal.pink(50), (r + col) / span)!;
    // the legend shows the colour of the chosen cell, ringed as it is
    final selected = colorAt(selRow, selCol);
    final count = available;
    final availText = count == null
        ? switch (noun) {
            'equations' => tr.homeEveryEquation,
            'place names' => tr.homeEveryPlaceName,
            _ => tr.homeEveryWord,
          }
        : switch (noun) {
            'equations' => tr.homeCountEquations(count, _thousands(count)),
            'place names' => tr.homeCountPlaces(count, _thousands(count)),
            _ => tr.homeCountWords(count, _thousands(count)),
          };
    final why = tooFew?.call(length);
    final summary = why != null
        ? '${sized(length)} · $why'
        : compact
        ? [
            sized(length),
            if (extra.isNotEmpty) extra.replaceAll(RegExp(r',\s*$'), ''),
            availText,
          ].join(' · ')
        : tr.homeSummaryFull(
            _levelName(levels[selCol].$1),
            sized(length),
            counted(tries),
            '$extra$availText',
          );
    final head = TextStyle(
      fontSize: captionSize,
      // set close: five columns (lockdown's hearts) share a 360 wide phone
      letterSpacing: -.4,
      height: compact ? 1.15 : 1.25,
      color: c.onSurface.withValues(alpha: dimAlpha),
    );

    // at large text a level's name can be wider than its column: then the
    // columns have their numbers, and the names go in a line under the head
    const bold = TextStyle(fontSize: captionSize, fontWeight: FontWeight.bold);
    final big = largerText(context);
    Widget grid(double labelWidth, bool named) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SizedBox(
              width: labelWidth,
              child: compact
                  ? Text(
                      hearts ? tr.gameHearts : tr.gameTries,
                      key: const ValueKey('difficulty-unit'),
                      style: const TextStyle(
                        fontSize: captionSize,
                        fontWeight: FontWeight.bold,
                      ),
                    )
                  : null,
            ),
            for (final (name, n) in levels)
              Expanded(
                child: Column(
                  children: [
                    Text(
                      compact && n != 0 ? '$n' : counted(n),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: captionSize,
                        height: compact ? 1.2 : null,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (named)
                      Text(
                        _levelName(name),
                        style: head,
                        textAlign: TextAlign.center,
                      ),
                  ],
                ),
              ),
          ],
        ),
        if (!named) ...[
          const SizedBox(height: 2),
          Wrap(
            key: const ValueKey('difficulty-names'),
            spacing: 12,
            children: [
              for (final (name, n) in levels)
                Text(
                  n == 0
                      ? _levelName(name)
                      : '${compact ? n : counted(n)} ${_levelName(name)}',
                  style: head.copyWith(letterSpacing: 0),
                ),
            ],
          ),
        ],
        SizedBox(height: compact ? 2 : 6),
        for (var r = 0; r < rows.length; r++)
          Row(
            children: [
              SizedBox(
                width: labelWidth,
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    sized(rows[r]),
                    style: const TextStyle(
                      fontSize: captionSize,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              for (var col = 0; col < cols; col++)
                Expanded(
                  child: _Cell(
                    color: tooFew?.call(rows[r]) == null
                        ? colorAt(r, col)
                        : colorAt(r, col).withValues(alpha: .25),
                    height: cellHeight ?? (compact ? 26 : 46),
                    selected: r == selRow && col == selCol,
                    label: [
                      counted(levels[col].$2),
                      sized(rows[r]),
                      ?tooFew?.call(rows[r]),
                    ].join(', '),
                    onTap: () => onChanged(levels[col].$2, rows[r]),
                  ),
                ),
            ],
          ),
        SizedBox(height: compact ? 4 : 12),
        Row(
          children: [
            _Ring(
              key: const ValueKey('difficulty-swatch'),
              color: selected,
              size: 16,
              radius: 4,
              gap: 1,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                summary,
                key: const ValueKey('difficulty-summary'),
                style: TextStyle(
                  fontSize: captionSize,
                  height: compact ? 1.25 : null,
                  color: c.onSurface.withValues(alpha: .8),
                ),
              ),
            ),
          ],
        ),
      ],
    );
    if (!big) return grid(_labelWidth, true);
    return LayoutBuilder(
      builder: (context, box) {
        // the row labels keep a line each where two fifths allow it
        final wanted = [
          lineWidth(context, hearts ? tr.gameHearts : tr.gameTries, bold),
          for (final n in rows) lineWidth(context, sized(n), bold),
        ].fold(0.0, (a, b) => a > b ? a : b);
        final labelWidth = (wanted + 9).clamp(_labelWidth, box.maxWidth * .4);
        final column = (box.maxWidth - labelWidth) / cols;
        final named = levels.every(
          (l) =>
              longestWordWidth(context, _levelName(l.$1), head) + 4 <= column,
        );
        return grid(labelWidth, named);
      },
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({
    required this.color,
    required this.selected,
    required this.label,
    required this.onTap,
    this.height = 46,
  });

  final double height;
  final Color color;
  final bool selected;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(radiusInner),
          // the chosen cell is ringed in the accent, inside its own edge
          child: selected
              ? _Ring(
                  key: const ValueKey('difficulty-selected'),
                  color: color,
                  height: height,
                  radius: radiusInner,
                  gap: 2,
                )
              : Container(
                  height: height,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(radiusInner),
                  ),
                ),
        ),
      ),
    );
  }
}

/// A patch of [color] ringed by a 2 px accent line inside its edge, with a
/// [gap] of the page colour between the line and the colour.
class _Ring extends StatelessWidget {
  const _Ring({
    super.key,
    required this.color,
    required this.radius,
    required this.gap,
    this.size,
    this.height,
  });

  final Color color;
  final double radius;
  final double gap;
  final double? size;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size ?? height,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: c.primary,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Container(
        decoration: BoxDecoration(
          color: color,
          border: Border.all(color: c.surface, width: gap),
          borderRadius: BorderRadius.circular(radius - 2),
        ),
      ),
    );
  }
}
