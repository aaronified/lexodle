import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'app_log.dart';
import 'custom_mode.dart';
import 'equations.dart';
import 'history.dart';
import 'l10n/tr.dart';
import 'logic.dart';
import 'main.dart';
import 'modes.dart';
import 'open_review.dart';
import 'pinch_squish.dart';
import 'players.dart';
import 'players_ui.dart' show FaceAvatar, faceName;
import 'resizable_panel.dart';
import 'share_link.dart' show colourOf;
import 'spoken.dart';
import 'tonal.dart';
import 'tiles/contour.dart';
import 'tiles/face.dart';
import 'tiles/look.dart';
import 'tiles/still.dart';
import 'ui.dart';
import 'ui_kit.dart';
import 'versus_game.dart';
import 'words.dart';

/// The end of a versus: whose boards are on show, one player at a time in the
/// mode's own layout, and everyone in a list under how it went. Yours show
/// first; the others' open once your own game is over.

/// The colours of the rows of one board; a tile of a row can have none.
typedef BoardColours = List<List<Mark?>>;

/// How a game went, for the table: its boards' colours, and the tries it took
/// (null when it was not solved).
typedef PlayedBoards = ({List<BoardColours> boards, int? score});

/// What the table asks of a custom mode: its rules, and what the guesses of a
/// player looked like on its boards.
class CustomTable {
  const CustomTable(this.mode, this.coloursOf);
  final CustomMode mode;
  final List<BoardColours> Function(List<String> guesses) coloursOf;
}

/// One player at the table.
class VersusSeat {
  const VersusSeat({
    required this.no,
    required this.face,
    required this.said,
    this.place,
    this.boards = const [],
    this.guesses = const [],
    this.colours = const [],
    this.typed = 0,
    this.typing = const {},
    this.playing = false,
  });

  /// Their place in [Versus.players]: you are the first.
  final int no;
  final PlayerFace face;

  /// How it went, or how far they are.
  final String said;

  /// Null for one who is not done.
  final int? place;

  /// The colours of their rows, by board; none while they are not told.
  final List<BoardColours> boards;

  /// Their guesses, '' for one that is not told; and in a blind game, the
  /// colours they gave them.
  final List<String> guesses, colours;

  /// Still at it in a live game, with this many tiles of the next row filled,
  /// on these of the boards.
  final bool playing;
  final int typed;
  final Set<int> typing;

  bool get you => face.you;

  /// Whether there are boards of theirs to show.
  bool get open => you || boards.any((b) => b.isNotEmpty);

  /// Whether they ended their game, and every guess of it is known.
  bool get told => !playing && guesses.isNotEmpty && !guesses.contains('');
}

/// Who plays, how each is doing, and whose boards are on show. It tells of
/// every change, of the game or of the choice.
class VersusTable extends ChangeNotifier {
  VersusTable(
    this.game, {
    required this.bank,
    required this.answers,
    required this.length,
    required this.tries,
    required this.mine,
    this.draw,
    this.custom,
    this.given = const [],
  }) {
    game.addListener(notifyListeners);
  }

  final VersusGame game;
  final WordBank bank;

  /// The words (or the equation), and the shape of the game; [tries] 0: no
  /// limit.
  final List<String> answers;
  final int length, tries;
  final Draw? draw;
  final CustomTable? custom;

  /// The words a rescue opened with.
  final List<String> given;

  /// Your own game, which is over.
  final PlayedBoards Function() mine;

  GameMode get mode => game.versus.mode;
  bool get _plain => bank.language.code == 'en';

  int _viewing = 0;

  /// The player whose boards are on show; yours, when theirs cannot be.
  VersusSeat get viewing {
    final all = seats;
    return all.where((s) => s.no == _viewing && s.open).firstOrNull ??
        all.firstWhere((s) => s.no == 0);
  }

  void view(int no) {
    if (no == _viewing) return;
    _viewing = no;
    notifyListeners();
  }

  /// On to the next player with boards to show ([by] 1), or back (-1), by the
  /// order of the list.
  void turn(int by) {
    final open = [
      for (final s in seats)
        if (s.open) s.no,
    ];
    final at = open.indexOf(viewing.no);
    view(open[(at + by) % open.length]);
  }

  bool get alone => game.versus.others.isEmpty;

  /// Everyone, the best first: ties share a place, and who is not done comes
  /// last.
  List<VersusSeat> get seats {
    final v = game.versus;
    final own = mine();
    // (how you did is known here before the server has it)
    int? rank(int no, VersusPlayer p) => no == 0
        ? own.score ?? 1000
        : p.done || v.over
        ? v.rank(p)
        : null;
    final ranks = [for (final (no, p) in v.players.indexed) rank(no, p)];
    final all = [
      for (final (no, p) in v.players.indexed)
        _seat(
          no,
          p,
          own,
          place: ranks[no] == null
              ? null
              : 1 + ranks.nonNulls.where((r) => r < ranks[no]!).length,
        ),
    ];
    return all..sort((a, b) {
      final by = (a.place ?? 1000).compareTo(b.place ?? 1000);
      return by != 0 ? by : a.no.compareTo(b.no);
    });
  }

  VersusSeat _seat(
    int no,
    VersusPlayer p,
    PlayedBoards own, {
    required int? place,
  }) {
    if (no == 0) {
      return VersusSeat(
        no: no,
        face: p.face,
        place: place,
        said: _result(own.score, own.boards),
        boards: own.boards,
      );
    }
    final sent = p.game?.sender;
    if (sent != null && sent.guesses.isNotEmpty) {
      final boards = coloursOf(sent.guesses);
      return VersusSeat(
        no: no,
        face: p.face,
        place: place,
        said: _result(p.score, boards),
        boards: boards,
        guesses: sent.guesses,
        colours: sent.colours,
      );
    }
    final them = game.them;
    final n = them.rows.length;
    if (!game.live) {
      return VersusSeat(
        no: no,
        face: p.face,
        place: place,
        said: place == null ? tr.playersNotYet : tr.gameNotSolved,
      );
    }
    // a live one: what came over the line, as it came
    final words = [
      for (var r = 0; r < n; r++) r < them.words.length ? them.words[r] : '',
    ];
    final boards = n > 0 && !words.contains('')
        ? coloursOf(words)
        : [
            for (var b = 0; b < mode.boards; b++)
              [
                for (final r in them.rows)
                  if (r.split('|') case final parts when b < parts.length)
                    if (parts[b].split('').map(colourOf).toList() case final m
                        when m.any((x) => x != null))
                      m,
              ],
          ];
    final playing = !game.themOver;
    final still = [
      for (final (b, rows) in boards.indexed)
        if (!_solved(rows)) b,
    ];
    return VersusSeat(
      no: no,
      face: p.face,
      place: place,
      said: place != null
          ? (p.score == null ? tr.gameNotSolved : _solvedIn(p.score!))
          : game.offline
          ? tr.playersOfflineClock
          : them.done
          ? tr.playersDoneIn('$n')
          : tries == 0
          ? tr.gameGuessCount(n)
          : tr.playersOnRow('${min(n + 1, tries)}', '$tries'),
      boards: boards,
      guesses: words,
      playing: playing,
      typed: playing ? them.typed : 0,
      // (a relay race is on one board at a time)
      typing: {...mode == GameMode.relay ? still.take(1) : still},
    );
  }

  String _solvedIn(int score) => game.versus.run
      ? tr.blitzSolvedCount(game.versus.shown(score))
      : tr.gameSolvedIn(score);

  String _result(int? score, List<BoardColours> boards) {
    if (score != null) return _solvedIn(score);
    if (!mode.multi) return tr.gameNotSolved;
    final solved = boards.where(_solved).length;
    return tr.gameCrossSolved(solved, mode.boards);
  }

  static bool _solved(BoardColours rows) =>
      rows.isNotEmpty && rows.last.every((m) => m == Mark.correct);

  final _coloured = <String, List<BoardColours>>{};

  /// What [guesses] looked like on each board, worked out once; nothing when
  /// they are not a game of it.
  List<BoardColours> coloursOf(List<String> guesses) =>
      _coloured.putIfAbsent(guesses.join(' '), () {
        try {
          return _colour(guesses);
        } catch (e) {
          appLog.w('versus', 'could not colour a game: ${e.runtimeType}');
          return const [];
        }
      });

  List<BoardColours> _colour(List<String> guesses) {
    if (guesses.any((g) => g.length != length)) return const [];
    if (custom case final own?) return own.coloursOf(guesses);
    if (mode.multi) {
      final g = MultiGame(mode, answers, guesses.length, plain: _plain);
      guesses.forEach(g.guess);
      return [for (final b in g.boards) b.marks];
    }
    var answer = answers.single;
    final marks = <List<Mark>>[];
    for (final (i, g) in guesses.indexed) {
      if (mode == GameMode.equations) {
        answer = settledEquation(answer, g, guesses.take(i).toList(), marks);
      }
      marks.add(evaluate(answer, g, plain: _plain));
    }
    return [marks];
  }

  /// Whether the analysis of [seat]'s game can open: a mode with skill to step
  /// through, and all of the guesses.
  bool reviewed(VersusSeat seat) =>
      custom == null &&
      mode.scored &&
      appState.allModesOpen &&
      (seat.you || seat.told);

  /// Opens the analysis of the game of [seat], another player's.
  Future<void> review(BuildContext context, VersusSeat seat) async {
    final said = await openTheirReview(
      context,
      bank,
      GameRow(
        id: 0,
        at: game.versus.ends.millisecondsSinceEpoch,
        lang: bank.language.code,
        mode: mode,
        length: length,
        tries: mode.unlimited ? noLimitTries : tries,
        pool: bank.answers(length).length,
        answers: answers,
        won: seat.boards.isNotEmpty && seat.boards.every(_solved),
        draw: draw ?? versusDraw(mode),
        given: given,
      ),
      seat.guesses,
      name: faceName(seat.face),
    );
    if (said != null && context.mounted) showToast(context, said);
  }

  @override
  void dispose() {
    game.removeListener(notifyListeners);
    super.dispose();
  }
}

/// Under the bar once your game is over: whose boards are on show, between two
/// arrows to the others'.
class VersusWheel extends StatelessWidget implements PreferredSizeWidget {
  const VersusWheel(this.table, {super.key});
  final VersusTable table;

  static const _height = 44.0;

  @override
  Size get preferredSize => const Size.fromHeight(_height + 4);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: table,
    builder: (context, _) {
      final c = Theme.of(context).colorScheme;
      final seat = table.viewing;
      final more = table.seats.where((s) => s.open).length > 1;
      Widget arrow(IconData icon, String label, int by) => IconButton(
        key: ValueKey(by > 0 ? 'versus-next' : 'versus-previous'),
        icon: Icon(icon, size: 22),
        color: c.onSurface,
        tooltip: label,
        onPressed: more ? () => table.turn(by) : null,
      );
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(pageMargin, 0, pageMargin, 4),
            child: Material(
              color: tonesOf(context).s1,
              borderRadius: BorderRadius.circular(radiusContainer),
              clipBehavior: Clip.antiAlias,
              child: SizedBox(
                height: _height,
                child: Row(
                  children: [
                    arrow(Icons.chevron_left, tr.homePrevious, -1),
                    Expanded(
                      child: Semantics(
                        container: true,
                        liveRegion: true,
                        child: Row(
                          key: const ValueKey('versus-viewing'),
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            FaceAvatar(seat.face, size: 26),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                faceName(seat.face),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                seat.said,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: captionSize,
                                  color: c.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    arrow(Icons.chevron_right, tr.homeNext, 1),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// The place of the boards: yours ([child]), or those of the player on show. A
/// swipe to the side goes on to the next. [page] makes the boards of a game
/// that ended, as its own page would show them; before [up] (your game is on,
/// or its end is still shown) it is yours alone.
class VersusBoards extends StatelessWidget {
  const VersusBoards({
    super.key,
    required this.table,
    required this.up,
    required this.page,
    required this.child,
  });
  final VersusTable? table;
  final bool up;
  final Widget Function(VersusSeat seat) page;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final table = this.table;
    if (table == null) return child;
    // (the same tree before and after the end, so your boards stay as they are)
    return GestureDetector(
      onHorizontalDragEnd: !up || table.alone
          ? null
          : (d) {
              final v = d.primaryVelocity ?? 0;
              if (v.abs() < 300 || PinchSquish.pinched) return;
              table.turn(v < 0 ? 1 : -1);
            },
      child: ListenableBuilder(
        listenable: table,
        builder: (context, _) {
          if (!up) return child;
          final seat = table.viewing;
          if (seat.you) return child;
          if (seat.told) {
            return KeyedSubtree(
              key: ValueKey('versus-of-${seat.no}-${seat.guesses.length}'),
              child: page(seat),
            );
          }
          return PinchSquish(
            mode: table.mode,
            builder: (_) => Opacity(
              opacity: table.game.offline ? .4 : 1,
              child: _LiveBoards(table, seat),
            ),
          );
        },
      ),
    );
  }
}

/// The boards of a player still at it, or whose guesses are not all known: laid
/// out as the mode's own.
class _LiveBoards extends StatelessWidget {
  const _LiveBoards(this.table, this.seat);
  final VersusTable table;
  final VersusSeat seat;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final multi = table.mode.multi;
      final length = table.length;
      final gap = multi ? 3.0 : 6.0;
      final tile = multi
          ? min(
              40.0,
              ((box.maxWidth - 32 - 14) / 2 - gap * (length - 1)) / length,
            )
          : min(56.0, (box.maxWidth - 22 - gap * (length - 1)) / length);
      final squish = appState.squishIn(table.mode);
      // (their rows are told by game, a board's by its own count)
      Widget board(int b) {
        final rows = b < seat.boards.length ? seat.boards[b] : const [];
        final open = seat.typing.contains(b);
        return Column(
          children: [
            for (
              var r = 0;
              r < (table.tries > 0 ? table.tries : max(6, rows.length + 1));
              r++
            )
              Padding(
                padding: EdgeInsets.only(bottom: gap),
                child: SpokenRow(
                  label: r < rows.length && seat.guesses[r].isNotEmpty
                      ? guessRowLabel(r + 1, seat.guesses[r], rows[r])
                      : null,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < length; i++) ...[
                        if (i > 0) SizedBox(width: gap),
                        if (open && r == rows.length && i < seat.typed)
                          _Filled(
                            key: ValueKey('typed-$b-$i'),
                            width: tile,
                            height: squish ? MarkTile.squishedHeight : tile,
                            seed: tileSeed(seat.no, b, r, i),
                          )
                        else
                          MarkTile(
                            r < rows.length && seat.guesses[r].isNotEmpty
                                ? seat.guesses[r][i]
                                : '',
                            mark: r < rows.length ? rows[r][i] : null,
                            size: tile,
                            squished: squish,
                            seed: tileSeed(seat.no, b, r, i),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        );
      }

      return SingleChildScrollView(
        key: const ValueKey('versus-live-boards'),
        padding: EdgeInsets.fromLTRB(
          11,
          8,
          11,
          8 + ResizablePanel.restHeight(context),
        ),
        child: StillBoards(
          child: multi
              ? Column(
                  children: [
                    for (var b = 0; b < table.mode.boards; b += 2)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            board(b),
                            if (b + 1 < table.mode.boards) board(b + 1),
                          ],
                        ),
                      ),
                  ],
                )
              : Center(child: board(0)),
        ),
      );
    },
  );
}

/// A tile of the row they are typing: filled, and never its letter.
class _Filled extends StatelessWidget {
  const _Filled({
    super.key,
    required this.width,
    required this.height,
    required this.seed,
  });
  final double width, height;
  final int seed;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: appState.tileLookChanges,
    builder: (context, _, _) => _shape(context),
  );

  Widget _shape(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant
        .withValues(alpha: .5);
    final look = tileLook;
    if (!look.bare) {
      return CustomPaint(
        size: Size(width, height),
        painter: ContourFill(
          look,
          TileFace(
            palette: TilePalette.of(context),
            mark: null,
            size: width,
            seed: TileFace.seedFor(seed, null),
          ),
          color,
          strip: height < width,
        ),
      );
    }
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(
          height < width ? 4 : (width < 30 ? radiusInner : radiusElement),
        ),
      ),
    );
  }
}

/// Everyone in the versus by place, each with their boards in small and a
/// button to the analysis of their game. A tap shows their boards. The first
/// [few] show, you among them, until it is opened to all.
class VersusList extends StatefulWidget {
  const VersusList(this.table, {super.key, this.onReview});
  final VersusTable table;

  /// Opens the analysis of your own game.
  final VoidCallback? onReview;

  static const few = 4;

  @override
  State<VersusList> createState() => _VersusListState();
}

class _VersusListState extends State<VersusList> {
  bool _all = false;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.table,
    builder: (context, _) {
      final c = Theme.of(context).colorScheme;
      final seats = widget.table.seats;
      final viewing = widget.table.viewing.no;
      var shown = seats;
      if (!_all && seats.length > VersusList.few) {
        shown = seats.take(VersusList.few).toList();
        // (you are always among them)
        if (!shown.any((s) => s.you)) {
          shown.last = seats.firstWhere((s) => s.you);
        }
      }
      return LayoutBuilder(
        builder: (context, box) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GroupedList(
              rows: [
                for (final s in shown)
                  _row(context, c, s, s.no == viewing, box.maxWidth),
              ],
            ),
            if (seats.length > VersusList.few)
              TextButton(
                key: const ValueKey('versus-all'),
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 48),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => setState(() => _all = !_all),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _all ? tr.endLess : tr.playersAll('${seats.length}'),
                      style: TextStyle(fontSize: captionSize, color: c.primary),
                    ),
                    const SizedBox(width: 4),
                    TablerIcon(
                      _all ? 'chevron-up' : 'chevron-down',
                      size: 18,
                      color: c.primary,
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    },
  );

  GroupRow _row(
    BuildContext context,
    ColorScheme c,
    VersusSeat s,
    bool selected,
    double width,
  ) {
    final table = widget.table;
    final ink = selected ? c.onSecondaryContainer : c.onSurfaceVariant;
    final name = faceName(s.face);
    final said = Text(s.said, maxLines: 2, overflow: TextOverflow.ellipsis);
    final boards = s.boards.every((b) => b.isEmpty)
        ? null
        : SmallBoards(
            s.boards,
            length: table.length,
            tries: table.tries,
            typed: s.typed,
            typing: s.typing,
            selected: selected,
            room: Size(width * .28, 44),
          );
    // four boards on a small phone, or with large text, would leave the name no
    // room: they go under it (168: the place, the picture, the button and the
    // space around them all)
    final under =
        boards != null &&
        width - 168 - boards.size.width <
            MediaQuery.textScalerOf(context).scale(76);
    return GroupRow(
      key: ValueKey('versus-seat-${s.no}'),
      selected: selected,
      chevron: false,
      onTap: s.open ? () => table.view(s.no) : null,
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 20,
            child: Text(
              s.place == null ? '–' : '${s.place}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
          ),
          const SizedBox(width: 8),
          FaceAvatar(s.face, size: 36),
        ],
      ),
      title: Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: (s.face.named || s.you) && s.open || selected
            ? null
            : TextStyle(
                color: c.onSurfaceVariant,
                fontWeight: s.face.named ? null : FontWeight.w400,
              ),
      ),
      subtitle: !under
          ? said
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                said,
                Padding(padding: const EdgeInsets.only(top: 6), child: boards),
              ],
            ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!under) ?boards,
          if (table.reviewed(s))
            IconButton(
              key: ValueKey('versus-review-${s.no}'),
              icon: const Icon(Icons.query_stats, size: 22),
              color: selected ? c.onSecondaryContainer : c.primary,
              tooltip: s.you ? tr.gameReview : tr.reviewTheirButton(name),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              onPressed: s.you
                  ? widget.onReview
                  : () => unawaited(table.review(context, s)),
            ),
        ],
      ),
    );
  }
}

/// Boards at a glance: a dot of its colour for each tile, one board beside the
/// next. It says nothing to a screen reader; the words beside it do.
class SmallBoards extends StatelessWidget {
  const SmallBoards(
    this.boards, {
    super.key,
    required this.length,
    required this.tries,
    required this.room,
    this.typed = 0,
    this.typing = const {},
    this.selected = false,
  });
  final List<BoardColours> boards;
  final int length, tries, typed;
  final Set<int> typing;
  final Size room;
  final bool selected;

  static const _between = 5.0;

  /// (With no limit of tries, a board is as long as it got.)
  int get _rows =>
      tries > 0 ? tries : max(6, boards.map((b) => b.length).reduce(max));

  /// The side of a tile. A gap is a quarter of one.
  double get _dot {
    final n = boards.length;
    return min(
      7,
      min(
        room.height / (_rows + (_rows - 1) / 4),
        (room.width - _between * (n - 1)) / n / (length + (length - 1) / 4),
      ),
    );
  }

  double get _wide => _dot * (length + (length - 1) / 4);

  /// What all of the boards take of [room].
  Size get size => Size(
    _wide * boards.length + _between * (boards.length - 1),
    _dot * (_rows + (_rows - 1) / 4),
  );

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return CustomPaint(
      size: size,
      painter: _SmallBoards(
        boards,
        length: length,
        rows: _rows,
        typed: typed,
        typing: typing,
        dot: _dot,
        step: _wide + _between,
        fill: (m) => m == Mark.absent
            ? (selected
                  ? c.onSecondaryContainer.withValues(alpha: .28)
                  : tonesOf(context).s3)
            : markColors(c, m).$1,
        line: selected
            ? c.onSecondaryContainer.withValues(alpha: .28)
            : c.outlineVariant,
        filled: c.onSurfaceVariant,
      ),
    );
  }
}

class _SmallBoards extends CustomPainter {
  _SmallBoards(
    this.boards, {
    required this.length,
    required this.rows,
    required this.typed,
    required this.typing,
    required this.dot,
    required this.step,
    required this.fill,
    required this.line,
    required this.filled,
  }) : _now = [for (final b in boards) b.length].join(',');
  final List<BoardColours> boards;
  final int length, rows, typed;
  final Set<int> typing;
  final double dot, step;
  final Color Function(Mark m) fill;
  final Color line, filled;
  final String _now;

  @override
  void paint(Canvas canvas, Size size) {
    final edge = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = min(1, dot / 5);
    for (final (b, board) in boards.indexed) {
      for (var r = 0; r < rows; r++) {
        for (var i = 0; i < length; i++) {
          final at = Offset(b * step + i * dot * 1.25, r * dot * 1.25);
          final box = RRect.fromRectAndRadius(
            at & Size.square(dot),
            Radius.circular(dot / 4),
          );
          final m = r < board.length && i < board[r].length
              ? board[r][i]
              : null;
          final next = r == board.length && i < typed && typing.contains(b);
          if (m != null || next) {
            canvas.drawRRect(
              box,
              Paint()..color = m == null ? filled : fill(m),
            );
          } else {
            canvas.drawRRect(box.deflate(edge.strokeWidth / 2), edge);
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(_SmallBoards old) =>
      old._now != _now ||
      old.typed != typed ||
      old.dot != dot ||
      old.line != line ||
      old.filled != filled;
}
