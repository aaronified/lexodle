import 'dart:async';
import 'dart:math' show max, min;

import 'package:flutter/material.dart';

import 'achievement_text.dart';
import 'l10n/tr.dart';
import 'logic.dart' show luckText;
import 'main.dart' show appState, players, socialStats;
import 'modes.dart';
import 'players.dart' show Asked, PlayerFace;
import 'players_ui.dart'
    show FaceAvatar, askedText, faceName, showNewVersusSheet;
import 'playstyle.dart';
import 'stats.dart';
import 'store.dart' show Achievement;
import 'ui.dart';
import 'ui_kit.dart';

/// The drawings of friends' and everyone's combined numbers (see stats.dart).

/// The icon a group is known by everywhere.
const friendsIcon = Icons.group, everyoneIcon = Icons.public;

String _pc(double share) => '${(share * 100).round()}%';

/// How many friends finished a daily of today and what share of today's players,
/// on a tile or a row of the today tab: said before the player finishes it, so
/// it says nothing of how it went. Nothing while it is not known.
class DoneBy extends StatelessWidget {
  const DoneBy(this.mode, {super.key, this.gap = 0});
  final GameMode mode;

  /// The space over it, while it is there.
  final double gap;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([socialStats, players]),
    builder: (context, _) {
      final day = socialStats.day(appState.lang);
      if (day == null) return const SizedBox.shrink();
      return Padding(
        padding: EdgeInsets.only(top: gap),
        child: FriendsAndShare(
          key: ValueKey('done-by-${mode.name}'),
          friends: socialStats.hasFriends ? day.friends(mode) : null,
          share: day.share(mode),
          what: tr.statsDone,
          shown: false,
        ),
      );
    },
  );
}

/// "3 friends, 42% of players: finished", for a screen reader.
String _said(int? friends, double? share, String what) {
  final who = [
    if (friends != null) tr.playersFriendCount(friends),
    if (share != null) tr.statsShareOf(_pc(share)),
  ];
  return '${who.join(', ')}: $what';
}

/// How many friends and what share of everyone, each by its icon: the one way it
/// is shown, wherever it is.
class FriendsAndShare extends StatelessWidget {
  const FriendsAndShare({
    super.key,
    this.friends,
    this.share,
    required this.what,
    this.shown = true,
  });

  /// Null: not shown (no friends yet, or too few players).
  final int? friends;
  final double? share;

  /// What they did or have: after the two, or, when not [shown], for a screen
  /// reader only.
  final String what;
  final bool shown;

  @override
  Widget build(BuildContext context) {
    final n = friends, part = share;
    if (n == null && part == null) return const SizedBox.shrink();
    final c = Theme.of(context).colorScheme;
    final ink = c.onSurfaceVariant;
    final style = TextStyle(fontSize: captionSize, color: ink);
    return Semantics(
      label: _said(n, part, what),
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (n != null) ...[
            Icon(friendsIcon, size: 14, color: n > 0 ? c.primary : ink),
            const SizedBox(width: 3),
            Text('$n', style: n > 0 ? _some(c) : style),
          ],
          if (n != null && part != null) const SizedBox(width: 8),
          if (part != null) ...[
            Icon(everyoneIcon, size: 13, color: ink),
            const SizedBox(width: 3),
            Text(_pc(part), style: style),
          ],
          if (shown) ...[
            const SizedBox(width: 8),
            Flexible(child: Text(what, style: style)),
          ],
        ],
      ),
    );
  }
}

/// A number of friends that is not 0.
TextStyle _some(ColorScheme c) => TextStyle(
  fontSize: captionSize,
  color: c.primary,
  fontWeight: FontWeight.w700,
);

/// The levels of an achievement, each with what share of players and how many
/// friends have it under it.
class LevelShares extends StatelessWidget {
  const LevelShares(this.a, this.have, {super.key, required this.levels});
  final Achievement a;
  final MedalShare have;

  /// What stands over each column: the dot or the icon of the level.
  final List<Widget> levels;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final ink = c.onSurfaceVariant;
    final style = TextStyle(fontSize: captionSize, color: ink);
    final friends = socialStats.hasFriends;
    Widget cell(Widget child) => Padding(
      padding: const EdgeInsets.only(top: 4, right: 14),
      child: Align(
        alignment: Alignment.centerLeft,
        widthFactor: 1,
        heightFactor: 1,
        child: child,
      ),
    );
    return Semantics(
      label: [
        for (var i = 0; i < a.count; i++)
          _said(
            friends ? have.friends(a.id, i) : null,
            have.share(a.id, i),
            '${tr.statsHave}, ${a.levels[i].medal.label}',
          ),
      ].join('. '),
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Table(
          key: ValueKey('shares-${a.id}'),
          defaultColumnWidth: const IntrinsicColumnWidth(),
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            TableRow(
              children: [const SizedBox(), for (final w in levels) cell(w)],
            ),
            if (have.players != null)
              TableRow(
                children: [
                  cell(Icon(everyoneIcon, size: 13, color: ink)),
                  for (var i = 0; i < a.count; i++)
                    cell(Text(_pc(have.share(a.id, i)!), style: style)),
                ],
              ),
            if (friends)
              TableRow(
                children: [
                  cell(Icon(friendsIcon, size: 14, color: ink)),
                  for (var i = 0; i < a.count; i++)
                    cell(
                      Text(
                        '${have.friends(a.id, i)}',
                        style: have.friends(a.id, i) > 0 ? _some(c) : style,
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// The tries everyone took, a bar for each, the player's own in the accent.
class TriesBars extends StatelessWidget {
  const TriesBars(this.group, {super.key, required this.tries, this.mine});
  final GroupNumbers group;

  /// The tries the daily allows.
  final int tries;

  /// The player's own: a number of tries, 0 for not solved, null for none.
  final int? mine;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final keys = <int?>[for (var i = 1; i <= tries; i++) i, null];
    final top = keys.map((k) => group.scores[k] ?? 0).fold(1, max);
    // (a number shrinks into its place, so the bars keep theirs)
    Widget number(String text, double height, double size, bool you) =>
        SizedBox(
          height: height,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              text,
              style: TextStyle(
                fontSize: size,
                fontWeight: you ? FontWeight.w700 : null,
                color: you ? c.primary : c.onSurfaceVariant,
              ),
            ),
          ),
        );
    Widget bar(int? k) {
      final n = group.scores[k] ?? 0;
      final you = mine != null && (mine == 0 ? k == null : k == mine);
      return Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            number(n == 0 ? '' : _pc(n / group.played), 16, 12, you),
            const SizedBox(height: 2),
            Container(
              height: max(2, 44.0 * n / top),
              decoration: BoxDecoration(
                color: you
                    ? c.primary
                    : c.onSurfaceVariant.withValues(alpha: .35),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(height: 4),
            number(k == null ? '✕' : '$k', 18, captionSize, you),
          ],
        ),
      );
    }

    return SizedBox(
      key: const ValueKey('tries-bars'),
      height: 86,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: tries > 8 ? 3 : 6,
        children: [for (final k in keys) bar(k)],
      ),
    );
  }
}

/// Friends and everyone, with the player over them: a line for each, a column
/// for each measure.
class GroupTable extends StatelessWidget {
  const GroupTable(
    this.groups, {
    super.key,
    this.you,
    this.words = false,
    this.risk = true,
    this.measures = true,
  });
  final Groups<GroupNumbers> groups;

  /// The player's own cells, as shown: solved, tries, skill, luck, risk.
  final List<String>? you;

  /// Whether the mean is of words solved (blitz), not of tries.
  final bool words;

  /// Whether the mode has a risk, and any of the three measures.
  final bool risk, measures;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final heads = [
      tr.gameSolved,
      words ? tr.playersWords : tr.gameTries,
      tr.gameSkill,
      tr.gameLuck,
      tr.gameRisk,
    ].take(!measures ? 2 : (risk ? 5 : 4)).toList();
    Color ink(int i) => switch (i) {
      2 => skillColor(c),
      3 => luckColor(c),
      _ => riskColor(c),
    };
    Widget cell(int i, String text, {bool bold = true}) => Expanded(
      // a longer word has a wider column; it shrinks when that is not enough
      flex: heads[i].length.clamp(5, 9),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerRight,
        child: Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Text(
            text,
            maxLines: 1,
            style: TextStyle(
              fontSize: captionSize,
              fontWeight: bold ? FontWeight.w700 : null,
              color: i > 1
                  ? ink(i)
                  : bold
                  ? c.onSurface
                  : c.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
    Widget line(Widget name, Iterable<String> cells, {bool bold = true}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              SizedBox(width: 100, child: name),
              for (final (i, text) in cells.take(heads.length).indexed)
                cell(i, text, bold: bold),
            ],
          ),
        );
    Widget name(IconData icon, String text, Color color, {bool bold = false}) =>
        Row(
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: captionSize,
                  color: color,
                  fontWeight: bold ? FontWeight.w700 : null,
                ),
              ),
            ),
          ],
        );
    List<String> cells(GroupNumbers g) => [
      _pc(g.share),
      g.mean?.toStringAsFixed(1) ?? '–',
      g.skill == null ? '–' : '${g.skill!.round()}',
      g.luck == null ? '–' : luckText(g.luck!),
      g.risk == null ? '–' : '${g.risk!.round()}',
    ];
    return Column(
      key: const ValueKey('group-table'),
      children: [
        line(const SizedBox(), heads, bold: false),
        if (you case final y?)
          line(name(Icons.person, tr.gameYou, c.primary, bold: true), y),
        if (groups.friends case final g?)
          line(
            name(friendsIcon, tr.playersFriendCount(g.players), c.onSurface),
            cells(g),
          ),
        if (groups.everyone case final g?)
          line(
            name(everyoneIcon, tr.statsAll(g.players), c.onSurface),
            cells(g),
          ),
      ],
    );
  }
}

/// A line of a chart of the player, their friends and everyone.
class GroupLine {
  const GroupLine(
    this.name,
    this.color,
    this.values, {
    this.dashed = false,
    this.wide = false,
  });
  final String name;
  final Color color;
  final List<double?> values;
  final bool dashed, wide;
}

/// The lines a chart draws, in the colours that mean them everywhere.
List<GroupLine> groupLines(
  ColorScheme c, {
  required List<double?> you,
  List<double?>? friends,
  List<double?>? everyone,
}) => [
  if (everyone != null)
    GroupLine(tr.gameEveryone, c.onSurfaceVariant, everyone, dashed: true),
  if (friends != null) GroupLine(tr.playersFriends, c.onSurface, friends),
  GroupLine(tr.gameYou, c.primary, you, wide: true),
];

/// One measure of the three over some periods.
class GroupChart extends StatelessWidget {
  const GroupChart({
    super.key,
    required this.lines,
    required this.low,
    required this.high,
    required this.marks,
    required this.selected,
    required this.onSelect,
    this.text,
  });
  final List<GroupLine> lines;
  final double low, high;

  /// The values with a line and a number of their own.
  final List<double> marks;

  /// The period picked, and what a tap or a drag calls to pick another.
  final int selected;
  final ValueChanged<int> onSelect;
  final String Function(double)? text;

  /// The width of the numbers beside the plot.
  static const _axis = 36.0;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final n = lines.fold(0, (a, l) => max(a, l.values.length));
    return LayoutBuilder(
      builder: (context, box) {
        void pick(Offset at) {
          if (n == 0) return;
          final x = (at.dx - _axis) / (box.maxWidth - _axis);
          onSelect((x * n).floor().clamp(0, n - 1));
        }

        return GestureDetector(
          key: const ValueKey('group-chart'),
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => pick(d.localPosition),
          onHorizontalDragUpdate: (d) => pick(d.localPosition),
          child: SizedBox(
            height: 150,
            width: double.infinity,
            child: CustomPaint(
              painter: _GroupPainter(
                this,
                grid: c.outlineVariant,
                ink: c.onSurface.withValues(alpha: dimAlpha),
                font: DefaultTextStyle.of(context).style.fontFamily,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _GroupPainter extends CustomPainter {
  _GroupPainter(this.w, {required this.grid, required this.ink, this.font});
  final GroupChart w;
  final Color grid, ink;
  final String? font;

  @override
  void paint(Canvas canvas, Size size) {
    const axis = GroupChart._axis, top = 8.0, bottom = 6.0;
    final plotW = size.width - axis, plotH = size.height - top - bottom;
    double y(double v) =>
        top + plotH * (1 - ((v - w.low) / (w.high - w.low)).clamp(0, 1));
    final n = w.lines.fold(0, (a, l) => max(a, l.values.length));
    double x(int i) => axis + plotW / n * (i + .5);
    for (final v in w.marks) {
      canvas.drawLine(
        Offset(axis, y(v)),
        Offset(size.width, y(v)),
        Paint()..color = grid,
      );
      final t = TextPainter(
        text: TextSpan(
          text: w.text?.call(v) ?? '${v.round()}',
          style: TextStyle(fontSize: captionSize, color: ink, fontFamily: font),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      t.paint(canvas, Offset(axis - t.width - 8, y(v) - t.height / 2));
    }
    canvas.drawLine(
      Offset(x(w.selected), top),
      Offset(x(w.selected), top + plotH),
      Paint()
        ..color = ink.withValues(alpha: .5)
        ..strokeWidth = 1,
    );
    for (final l in w.lines) {
      final stroke = Paint()
        ..color = l.color
        ..strokeWidth = l.wide ? 2.5 : 1.75
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      final dot = Paint()..color = l.color;
      double? at(int i) => i < 0 || i >= l.values.length ? null : l.values[i];
      var run = Path();
      for (var i = 0; i < l.values.length; i++) {
        final v = at(i);
        if (v == null) continue;
        final here = Offset(x(i), y(v));
        if (i == w.selected) canvas.drawCircle(here, 4.5, dot);
        if (at(i - 1) == null) {
          run = Path()..moveTo(here.dx, here.dy);
          // (a period with none on either side has no line)
          if (at(i + 1) == null) canvas.drawCircle(here, 1.75, dot);
        } else {
          run.lineTo(here.dx, here.dy);
        }
        if (at(i + 1) != null) continue;
        if (!l.dashed) {
          canvas.drawPath(run, stroke);
          continue;
        }
        for (final m in run.computeMetrics()) {
          for (var d = 0.0; d < m.length; d += 9) {
            canvas.drawPath(m.extractPath(d, min(d + 5, m.length)), stroke);
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(_GroupPainter old) => true;
}

/// The name of each line of a chart with its value where it is picked: the
/// legend and the numbers in one.
class GroupLegend extends StatelessWidget {
  const GroupLegend(this.lines, this.at, this.text, {super.key});
  final List<GroupLine> lines;
  final int at;
  final String Function(double) text;

  @override
  Widget build(BuildContext context) {
    Widget sample(GroupLine l) => SizedBox(
      width: 16,
      child: Row(
        spacing: 2,
        children: [
          for (var i = 0; i < (l.dashed ? 3 : 1); i++)
            Expanded(
              child: Container(height: l.wide ? 3 : 2, color: l.color),
            ),
        ],
      ),
    );
    return Row(
      children: [
        for (final l in lines.reversed)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  switch (at < l.values.length ? l.values[at] : null) {
                    final v? => text(v),
                    null => '–',
                  },
                  style: TextStyle(
                    fontSize: 20,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                    color: l.color,
                  ),
                ),
                Row(
                  children: [
                    sample(l),
                    const SizedBox(width: 6),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          l.name,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: captionSize,
                            color: l.color,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A playstyle: its icon, name and what it does, the numbers it comes from and
/// the habits it is read from.
class StyleView extends StatelessWidget {
  const StyleView(this.s, {super.key});
  final StyleNumbers s;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final p = s.style;
    Widget habit(Behaviour b, {required bool on}) {
      final share = s.habits[b] ?? 0;
      final own = behaviourColor(c, b.label);
      final color = on ? own : own.withValues(alpha: .6);
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          children: [
            TablerIcon(b.icon, size: 18, color: color),
            const SizedBox(width: 8),
            SizedBox(
              width: 92,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  b.title,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: on ? FontWeight.bold : null,
                    color: color,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: share / 100,
                  minHeight: 4,
                  color: color,
                  backgroundColor: c.outlineVariant.withValues(alpha: .5),
                ),
              ),
            ),
            SizedBox(
              width: 44,
              child: Text(
                '${share.round()}%',
                textAlign: TextAlign.right,
                style: TextStyle(fontSize: captionSize, color: color),
              ),
            ),
          ],
        ),
      );
    }

    String whole(double? v) => v == null ? '–' : '${v.round()}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TonalCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Caption(tr.homePlaystyleOf(s.mode.label)),
              const SizedBox(height: 12),
              Row(
                children: [
                  TablerIcon(
                    p?.icon ?? 'puzzle',
                    size: 44,
                    color: p == null
                        ? c.onSurfaceVariant
                        : behaviourColor(c, p.early.label),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p?.name ?? tr.homeNotRated,
                          key: const ValueKey('their-style'),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          p?.blurb ??
                              (s.games < minRatedGames
                                  ? tr.statsNeedsGames(minRatedGames)
                                  : tr.homeNotEnoughGuesses),
                          style: TextStyle(
                            fontSize: captionSize,
                            height: 1.4,
                            color: c.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (s.games > 0) ...[
                const SizedBox(height: 16),
                StatsStrip([
                  (whole(s.skill), tr.gameSkill, skillColor(c)),
                  (
                    s.luck == null ? '–' : luckText(s.luck!),
                    tr.gameLuck,
                    luckColor(c),
                  ),
                  (whole(s.risk), tr.gameRisk, riskColor(c)),
                  ('${s.games}', tr.homeGames, null),
                ]),
              ],
            ],
          ),
        ),
        if (s.games > 0) ...[
          const SizedBox(height: 12),
          TonalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Caption(tr.homeEarlyGame),
                for (final b in Behaviour.values)
                  if (b.phase == Phase.early) habit(b, on: b == p?.early),
                const SizedBox(height: 14),
                Caption(tr.homeEndGame),
                for (final b in Behaviour.values)
                  if (b.phase == Phase.end) habit(b, on: b == p?.end),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// A player of a leaderboard, tapped: the playstyle, and for another one whose
/// name shows what can be done with them. One who hides the name is "a player",
/// with nothing that says who it is.
Future<void> showPlayerSheet(
  BuildContext context,
  PlayerFace f,
  StyleNumbers s,
) => showAppSheet<void>(
  context,
  builder: (sheet) {
    final c = Theme.of(sheet).colorScheme;
    void close(Future<void> Function() then) {
      Navigator.pop(sheet);
      unawaited(then());
    }

    Widget label(String text) =>
        FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1));
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetHeader(
              title: Row(
                children: [
                  FaceAvatar(f),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      faceName(f),
                      overflow: TextOverflow.ellipsis,
                      style: f.named || f.you
                          ? null
                          : TextStyle(
                              color: c.onSurfaceVariant,
                              fontWeight: FontWeight.w400,
                            ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(pageMargin, 4, pageMargin, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  StyleView(s),
                  if (!f.you) const SizedBox(height: 16),
                  if (!f.you && f.id.isNotEmpty)
                    Row(
                      spacing: 10,
                      children: [
                        if (!f.friend)
                          Expanded(
                            child: OutlinedButton(
                              key: const ValueKey('player-add'),
                              onPressed: () =>
                                  close(() => _addFriend(context, f)),
                              child: label(tr.statsAddFriend),
                            ),
                          ),
                        Expanded(
                          child: FilledButton(
                            key: const ValueKey('player-versus'),
                            onPressed: () => close(
                              () => showNewVersusSheet(context, with_: f),
                            ),
                            child: label(tr.playersPlayVersus),
                          ),
                        ),
                      ],
                    )
                  else if (!f.you)
                    Text(
                      tr.statsHidesName,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: c.onSurfaceVariant),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  },
);

Future<void> _addFriend(BuildContext context, PlayerFace f) async {
  final messenger = ScaffoldMessenger.of(context);
  final asked = await players.askFriend(f.id);
  final now = players.friends?.friends.any((x) => x.face.id == f.id) ?? false;
  showToastOn(
    messenger,
    asked != Asked.done
        ? askedText(asked)
        : now
        ? tr.playersNowFriends
        : tr.playersAskedToast,
  );
}
