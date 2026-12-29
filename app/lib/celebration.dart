import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'app_log.dart';
import 'confetti.dart';
import 'lex_widgets.dart' show LexChip;
import 'main.dart' show appState;
import 'motion.dart';
import 'sounds.dart';
import 'store.dart' show Achievement;
import 'ui.dart';

/// What the end of a game played here and now does: its sound and, for a win,
/// the hop of the winning row and the confetti, with the end panel held back
/// until the hop is over ([holding]); then the toast of what it earned. A game
/// opened again never calls [begin], so nothing of it is played again.
class GameEnd {
  GameEnd({
    required TickerProvider vsync,
    required this.context,
    required this.onChange,
  }) : hop = AnimationController(vsync: vsync, duration: hopTime);

  /// The winning row hops in a wave.
  static const hopTime = Duration(milliseconds: 660);

  /// When in the hop the confetti starts.
  static const confettiAt = Duration(milliseconds: 420);

  /// How long after the end panel the achievement is told.
  static const toastAfter = Duration(milliseconds: 600);

  final BuildContext Function() context;

  /// Called when the end panel may come after being held.
  final VoidCallback onChange;
  final AnimationController hop;

  /// Whether the end panel waits for the hop.
  bool get holding => _holding;
  bool _holding = false;

  bool? _won;
  bool _played = false;
  bool _hopping = false;
  bool _panelUp = false;
  (List<Achievement>, int)? _medals;
  Timer? _confetti, _release, _toast;

  /// A game has just ended.
  void begin({required bool won}) {
    reset();
    _won = won;
    _holding = won && !Motion.off(context());
  }

  /// The last row has turned: the sound, and for a win the celebration. Does
  /// nothing unless a game [begin]s, and only once.
  void play() {
    final won = _won;
    if (won == null || _played) return;
    _played = true;
    try {
      won ? Sounds.won() : Sounds.lost();
      if (!_holding) {
        _up();
        return;
      }
      _hopping = true;
      hop.forward(from: 0);
      _confetti = Timer(confettiAt, () => Confetti.rain(context()));
      _release = Timer(hopTime, release);
    } catch (e) {
      appLog.w('celebration', 'could not celebrate: ${e.runtimeType}');
      _holding = false;
      _hopping = false;
      _panelUp = true;
    }
  }

  /// Brings the end panel now: the hop is over, or the screen was tapped.
  void release() {
    if (!_hopping) return;
    _hopping = false;
    _holding = false;
    _release?.cancel();
    try {
      onChange();
      _up();
    } catch (e) {
      appLog.w('celebration', 'could not show the end: ${e.runtimeType}');
    }
  }

  void _up() {
    _panelUp = true;
    _tell();
  }

  /// What the game [earned] and the lex [paid] for it, told once the end panel
  /// is up (the two may come in either order).
  void medals(List<Achievement> earned, Map<String, int> paid) {
    if (_won == null || earned.isEmpty) return;
    _medals = (List.of(earned), lexPaid(earned, paid));
    _tell();
  }

  void _tell() {
    final m = _medals;
    if (!_panelUp || m == null) return;
    _medals = null;
    _toast = Timer(toastAfter, () => showMedalToast(context(), m.$1, m.$2));
  }

  /// Forgets the game: its timers stop and nothing is held.
  void reset() {
    _confetti?.cancel();
    _release?.cancel();
    _toast?.cancel();
    _medals = null;
    _won = null;
    _played = false;
    _holding = false;
    _hopping = false;
    _panelUp = false;
    hop.value = 0;
  }

  void dispose() {
    _confetti?.cancel();
    _release?.cancel();
    _toast?.cancel();
    hop.dispose();
  }
}

/// Tile [index] of a winning row of [count], hopping as [hop] runs: each
/// starts a little after the one before it, up, down and a small bounce.
class HopTile extends StatelessWidget {
  const HopTile({
    super.key,
    required this.hop,
    required this.index,
    required this.count,
    required this.child,
  });

  /// Null for a tile of a row that does not hop.
  final Animation<double>? hop;
  final int index;
  final int count;
  final Widget child;

  static const _one = 420;

  static final _path = TweenSequence<double>([
    for (final (from, to, weight) in [
      (0.0, -18.0, 40.0),
      (-18.0, 0.0, 32.0),
      (0.0, -5.0, 14.0),
      (-5.0, 0.0, 14.0),
    ])
      TweenSequenceItem(
        tween: Tween(
          begin: from,
          end: to,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: weight,
      ),
  ]);

  @override
  Widget build(BuildContext context) {
    // every tile is built the same way, so one that starts to hop keeps its
    // state (and its flip)
    final animation = hop ?? const AlwaysStoppedAnimation<double>(0);
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final total = GameEnd.hopTime.inMilliseconds;
        // 60 ms apart, closer in a long row so the wave is over in time
        final apart = count < 2 ? 0.0 : min(60.0, (total - _one) / (count - 1));
        final t = ((animation.value * total - apart * index) / _one).clamp(
          0.0,
          1.0,
        );
        return Transform.translate(
          offset: Offset(0, t == 0 || t == 1 ? 0 : _path.transform(t)),
          child: child,
        );
      },
    );
  }
}

/// A small burst from the middle of what [key] is on, once it is laid out.
void burstFrom(GlobalKey key) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    try {
      final at = key.currentContext;
      final box = at?.findRenderObject();
      if (at == null || box is! RenderBox || !box.hasSize) return;
      Confetti.burst(at, box.localToGlobal(box.size.center(Offset.zero)));
    } catch (e) {
      appLog.w('celebration', 'no burst: ${e.runtimeType}');
    }
  });
}

/// The lex [paid] (by achievement id) for [earned].
int lexPaid(List<Achievement> earned, Map<String, int> paid) =>
    earned.fold(0, (sum, a) => sum + (paid[a.id] ?? 0));

/// Tells of the achievements just [earned]: a toast that pops, with the first
/// one's icon and name, how many more there are and the lex they paid, a small
/// burst and a sound. Nothing on a screen that is no longer in front.
void showMedalToast(
  BuildContext context,
  List<Achievement> earned, [
  int lex = 0,
]) {
  try {
    if (earned.isEmpty || !context.mounted) return;
    if (!appState.stepOpen('achievements')) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    final messenger = ScaffoldMessenger.of(context);
    // the messenger builds the toast in every screen's scaffold, those behind
    // too: no GlobalKey in it, and one burst between them
    var burst = false;
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        toastBar(
          messenger,
          _MedalToast(
            key: const ValueKey('medal-toast'),
            onShown: (at) {
              if (burst) return;
              burst = true;
              Confetti.burst(at.$1, at.$2);
            },
            earned: earned,
            lex: appState.lexUnlocked ? lex : 0,
          ),
          const Duration(seconds: 2),
        ),
      );
    Sounds.earned();
  } catch (e) {
    appLog.w('celebration', 'no toast: ${e.runtimeType}');
  }
}

class _MedalToast extends StatelessWidget {
  const _MedalToast({
    super.key,
    required this.onShown,
    required this.earned,
    required this.lex,
  });

  /// Told where the icon of the toast on the screen in front is.
  final ValueChanged<(BuildContext, Offset)> onShown;
  final List<Achievement> earned;
  final int lex;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final content = Row(
      children: [
        _Shown(
          onShown: onShown,
          child: TablerIcon(
            earned.first.icon,
            size: 24,
            color: c.onInverseSurface,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            earned.length > 1
                ? '${earned.first.title} +${earned.length - 1}'
                : earned.first.title,
          ),
        ),
        if (lex > 0) ...[const SizedBox(width: 8), LexChip(lex, plus: true)],
      ],
    );
    if (Motion.off(context)) return content;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 250),
      child: content,
      builder: (context, t, child) {
        // from a little small and low, a touch past its size, and back
        final up = min(1.0, t / .7);
        final scale = t < .7 ? .85 + .19 * up : 1.04 - .04 * (t - .7) / .3;
        return Transform.translate(
          offset: Offset(0, 14 * (1 - up)),
          child: Transform.scale(scale: scale, child: child),
        );
      },
    );
  }
}

/// Tells [onShown] where [child] is, once it is laid out on the screen in
/// front.
class _Shown extends StatefulWidget {
  const _Shown({required this.onShown, required this.child});
  final ValueChanged<(BuildContext, Offset)> onShown;
  final Widget child;

  @override
  State<_Shown> createState() => _ShownState();
}

class _ShownState extends State<_Shown> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
        final box = context.findRenderObject();
        if (box is! RenderBox || !box.hasSize) return;
        widget.onShown((
          context,
          box.localToGlobal(box.size.center(Offset.zero)),
        ));
      } catch (e) {
        appLog.w('celebration', 'no burst: ${e.runtimeType}');
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
