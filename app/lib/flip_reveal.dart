import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'app_log.dart';
import 'logic.dart';
import 'sounds.dart';
import 'tiles/look.dart';
import 'tiles/view.dart';

/// The flips of the boards (see [FlipReveal]) and how long they take. A row is
/// turned in under half a second, and nothing waits for it: the next letters
/// are typed while it turns, the keys take their colours tile by tile, and a
/// new guess ends the flips still running (see [RowFlip]).
class Flips {
  /// Whether the flips (and every other animation, see `Motion.off`) are over
  /// at once. A test turns it on for the whole run
  /// (test/flutter_test_config.dart), so a game screen settles the moment a
  /// guess is made.
  static bool instant = false;

  /// How long one tile takes to flip, and how long after the one before it a
  /// tile of a row starts (see [staggerOf]: less in a long row).
  static const tile = Duration(milliseconds: 250);
  static const stagger = Duration(milliseconds: 45);

  /// The longest a whole row takes, whatever its length.
  static const rowMax = Duration(milliseconds: 450);

  /// A quick flip: a tile whose colour the player changed.
  static const quick = Duration(milliseconds: 160);

  /// How long after the one before it a tile of a row of [n] starts: [stagger],
  /// or less so that the whole row is over within [rowMax].
  static Duration staggerOf(int n) {
    if (n <= 1) return Duration.zero;
    final fit = (rowMax - tile).inMilliseconds ~/ (n - 1);
    return Duration(milliseconds: min(stagger.inMilliseconds, fit));
  }

  /// How long after the guess tile [i] of a row of [n] starts to turn.
  static Duration delayOf(int i, int n) => staggerOf(n) * i;

  /// How long a row of [n] tiles takes to flip.
  static Duration rowTime(int n) => staggerOf(n) * (n - 1) + tile;
}

/// The flip of the row whose guess has just been made, as the page that shows
/// it follows it: [row] is that row (-1 with none), [turned] how many of its
/// tiles show their colour so far (a tile shows it half way through its turn).
/// The page is told at each tile, so the keys can take the colours one by one,
/// and when the row is done, which is when the end panel may come. Starting
/// another, or [stop], ends it at once: nothing queues behind a flip. It tells
/// its listeners at each of those moments: the keys listen, so that a tile
/// that turns builds them again and not the page.
class RowFlip extends ChangeNotifier {
  int row = -1;
  int turned = 0;
  int _n = 0;
  Duration _end = Duration.zero;
  Timer? _timer;

  bool get running => row >= 0;

  Completer<void>? _over;

  /// When no row is turning any more: at once with none turning, and after a
  /// flip that cut this one short. What a guess sets off that nobody sees yet
  /// (its analysis, the look-ups) waits for it, so the phone has nothing else
  /// to do while the tiles turn.
  Future<void> rest() async {
    while (running) {
      await (_over ??= Completer<void>()).future;
    }
  }

  void _rested() {
    _over?.complete();
    _over = null;
  }

  /// Counts up with each change (a start, a tile, the end): a [FlipReveal] or
  /// a [FlipReveal] given it as its epoch ends a flip left running when a new
  /// guess is made.
  int epoch = 0;

  /// Begins the flip of [row], of [n] tiles; [onChange] is called as each tile
  /// shows its colour and when the row is done.
  void start(int row, int n, {required VoidCallback onChange}) {
    stop();
    epoch++;
    if (n <= 0) return;
    this.row = row;
    _n = n;
    _end = Flips.rowTime(n);
    final half = Flips.tile ~/ 2;
    void step() {
      try {
        if (turned < _n) {
          turned++;
          // the next tile's middle, or after the last the end of the row
          final next = turned < _n
              ? Flips.staggerOf(_n)
              : _end - Flips.delayOf(_n - 1, _n) - half;
          _timer = Timer(next, step);
        } else {
          this.row = -1;
          turned = 0;
          _timer = null;
        }
        onChange();
        notifyListeners();
        if (!running) _rested();
      } catch (e) {
        appLog.w('flip', 'a row flip step failed: ${e.runtimeType}');
        stop();
      }
    }

    _timer = Timer(half, step);
  }

  /// Ends the flip now: no timer is left, and the row counts as turned.
  void stop() {
    _timer?.cancel();
    _timer = null;
    row = -1;
    turned = 0;
    _rested();
  }
}

/// Shows what [builder] makes of [value], and when [value] changes turns over
/// like a card: the old face goes edge-on, the new face comes up. One
/// controller runs the whole flip, after [delay], so every tile of a row takes
/// the same time, whatever else is happening on the screen: the delay and the
/// duration are read when the flip starts, and a rebuild in mid-flip does not
/// change them. A first build, a test, and the reduced motion setting show the
/// new face at once, and so does a change of [epoch] while a flip is running
/// (a new guess was made: the flips of the row before it are over).
class FlipReveal extends StatefulWidget {
  const FlipReveal({
    super.key,
    required this.value,
    required this.builder,
    this.delay = Duration.zero,
    this.duration = Flips.tile,
    this.epoch,
    this.markOf,
    this.sounding = false,
    this.look,
  });

  /// The look the tile under it is drawn in, when not the one in use.
  final TileLook? look;

  /// For a letter tile: the colour in a [value]. The tile under it is then told
  /// of the change (see [TileScope]), so the chosen style can move with it.
  final Mark? Function(Object? value)? markOf;

  /// Whether a change of colour here is the player's to hear: a row being
  /// revealed, or a colour given or taken off by hand.
  final bool sounding;

  /// What is shown; a change of it is a flip.
  final Object? value;
  final Widget Function(BuildContext context, Object? value) builder;
  final Duration delay;
  final Duration duration;

  /// A change of it, with [value] as it was, ends a running flip at once.
  final Object? epoch;

  @override
  State<FlipReveal> createState() => _FlipRevealState();
}

class _FlipRevealState extends State<FlipReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) {
        setState(() => _running = false);
      }
    });
  late Object? _from = widget.value;
  late Object? _to = widget.value;
  var _running = false;

  /// The delay and the length of the flip that is running, as it started.
  var _delay = Duration.zero;
  var _duration = Flips.tile;

  Timer? _sound;

  /// The sound of the change from [old] to the new value, as the tile starts to
  /// turn. A reveal of the bare tile has the row's own sound (see the pages).
  void _hear(Object? old) {
    _sound?.cancel();
    final markOf = widget.markOf;
    if (markOf == null || !widget.sounding) return;
    try {
      final from = markOf(old), to = markOf(widget.value);
      if (from == to) return;
      final quick = widget.duration <= Flips.quick;
      final still = Flips.instant || MediaQuery.disableAnimationsOf(context);
      // with nothing turning a revealed row has one sound, the page's
      if (!quick && still) return;
      final look = widget.look ?? tileLook;
      if (!quick && look.bare) return;
      final name = look.sound(to, quick: quick);
      if (still || widget.delay <= Duration.zero) {
        Sounds.tileChange(name);
      } else {
        _sound = Timer(widget.delay, () => Sounds.tileChange(name));
      }
    } catch (e) {
      appLog.w('flip', 'a tile sound failed: ${e.runtimeType}');
    }
  }

  /// How far through the flip the tile is, 0 to 1, after its delay.
  double get _t {
    final total = _delay + _duration;
    if (_duration <= Duration.zero) return 1;
    final ms = _c.value * total.inMilliseconds;
    return ((ms - _delay.inMilliseconds) / _duration.inMilliseconds).clamp(
      0.0,
      1.0,
    );
  }

  /// Ends the flip now, on the face it was turning to.
  void _snap() {
    _c.stop();
    _running = false;
    _from = _to = widget.value;
  }

  @override
  void didUpdateWidget(FlipReveal old) {
    super.didUpdateWidget(old);
    if (old.value == widget.value) {
      // a new guess was made while this tile was still turning: it is over
      if (_running && old.epoch != widget.epoch) _snap();
      return;
    }
    _hear(old.value);
    if (Flips.instant ||
        MediaQuery.disableAnimationsOf(context) ||
        widget.delay + widget.duration <= Duration.zero) {
      _snap();
      return;
    }
    // a change in mid-flip goes on from the face that is on show
    _from = _running && _t >= .5 ? _to : (_running ? _from : _to);
    _to = widget.value;
    _running = true;
    _delay = widget.delay;
    _duration = widget.duration;
    _c.duration = _delay + _duration;
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    _sound?.cancel();
    _c.dispose();
    super.dispose();
  }

  /// [child], told of the change at [t] when it is a letter tile. Always the
  /// same tree, so the tile keeps its state as a flip starts and ends.
  Widget _scope(double t, Widget child) {
    final markOf = widget.markOf;
    if (markOf == null) return child;
    return TileScope(
      from: markOf(_running ? _from : _to),
      to: markOf(_to),
      t: _running ? t : 1,
      quick: _duration <= Flips.quick,
      child: child,
    );
  }

  (FlipReveal, Object?)? _shownOf;
  late Widget _shown;

  /// The tile showing [face], the same widget for as long as it does: a frame
  /// of the flip then builds only what moves (see [TileScope]), not the tile.
  Widget _showing(Object? face) {
    if (_shownOf != (widget, face)) {
      _shownOf = (widget, face);
      _shown = Builder(builder: (context) => widget.builder(context, face));
    }
    return _shown;
  }

  @override
  Widget build(BuildContext context) {
    if (!_running) {
      return _scope(
        1,
        Builder(builder: (context) => widget.builder(context, _to)),
      );
    }
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = _t;
        final face = t < .5 ? _from : _to;
        final turn = t < .5
            ? Curves.easeIn.transform(t * 2)
            : 1 - Curves.easeOut.transform((t - .5) * 2);
        // a split flap does its own turning
        final turns =
            widget.markOf == null ||
            ((widget.look ?? tileLook).style?.turnsOver ?? true);
        return _scope(
          t,
          Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, .0024)
              ..rotateX(turns ? -turn * pi / 2 : 0),
            child: _showing(face),
          ),
        );
      },
    );
  }
}
