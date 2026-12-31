import 'dart:math';

import 'package:flutter/material.dart';

import 'app_log.dart';
import 'haptics.dart';

import 'l10n/tr.dart';
import 'liar.dart';
import 'liar_mark.dart';
import 'main.dart' show appState;
import 'modes.dart';
import 'motion.dart';
import 'page_column.dart';
import 'settings_button.dart';
import 'sounds.dart';
import 'spoken.dart';
import 'spot_lie.dart';
import 'ui.dart';
import 'ui_kit.dart' show LearnTitle;
import 'words.dart';

/// "spot the lie", a drill of liar: a few rows of a game, one tile of each
/// lying, and only one set of lies fits the words there are. The player taps
/// each row's lie. Boards grow from 3 rows to 6 as they are solved. Nothing is
/// scored or kept: learn is not.
class SpotPage extends StatefulWidget {
  const SpotPage({super.key, required this.bank, this.seed});
  final WordBank bank;

  /// Fixes the boards drawn, for a test; null draws at random.
  final int? seed;

  /// The rows of the next board, for as long as the app runs.
  static int size = spotMinRows;

  @override
  State<SpotPage> createState() => _SpotPageState();
}

class _SpotPageState extends State<SpotPage> {
  late final _rng = Random(widget.seed);
  SpotBoard? _board;
  bool _failed = false;
  final _found = <int>{};

  /// Whether the last tap was the lie of its row; null before the first.
  bool? _right;

  /// The tile last tapped in vain, and how often one was, to shake it.
  (int, int)? _wrongAt;
  int _wrongs = 0;
  int _serial = 0;

  bool get _done => _board != null && _found.length == _board!.rows.length;

  @override
  void initState() {
    super.initState();
    // after the frame: it tells the screens, which may still be building
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        appState.markSpotSeen();
      } catch (e) {
        appLog.w('learn', 'could not mark the drill seen: ${e.runtimeType}');
      }
    });
    _next();
  }

  Future<void> _next() async {
    final serial = ++_serial;
    setState(() {
      _board = null;
      _failed = false;
      _found.clear();
      _right = null;
      _wrongAt = null;
    });
    SpotBoard? board;
    try {
      const length = 5;
      board = await makeSpotBoard(
        answers: widget.bank.answers(length),
        weights: widget.bank.drawWeights(
          length,
          appState.drawOf(GameMode.liar),
        ),
        accepted: widget.bank.guessable(length),
        size: SpotPage.size,
        rng: _rng,
        plain: widget.bank.language.code == 'en',
        cancelled: () => !mounted || serial != _serial,
      );
    } catch (e) {
      appLog.w('learn', 'could not build a board: ${e.runtimeType}');
    }
    if (!mounted || serial != _serial) return;
    setState(() {
      _board = board;
      _failed = board == null;
    });
  }

  void _tap(int r, int i) {
    final board = _board;
    if (board == null || _found.contains(r)) return;
    final right = board.rows[r].lie?.at == i;
    setState(() {
      _right = right;
      if (right) {
        _found.add(r);
        _wrongAt = null;
        if (_done) SpotPage.size = min(SpotPage.size + 1, spotMaxRows);
      } else {
        _wrongAt = (r, i);
        _wrongs++;
      }
    });
    try {
      if (right) {
        Haptics.fire(_done ? Haptic.win : Haptic.key);
        if (_done) Sounds.won();
      } else {
        Sounds.reject();
      }
    } catch (e) {
      appLog.w('learn', 'could not play the answer: ${e.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final dim = c.onSurface.withValues(alpha: dimAlpha);
    final board = _board;
    return Scaffold(
      appBar: AppBar(
        title: LearnTitle(
          tr.learnSpotTitle,
          flag: widget.bank.language.flag,
          icon: 'zoom-question',
        ),
        actions: const [SettingsButton()],
      ),
      body: SafeArea(
        child: PageColumn(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(pageMargin, 12, pageMargin, 24),
            children: [
              if (_failed)
                Caption(tr.gameNoPosition, textAlign: TextAlign.center)
              else if (board == null)
                Caption(tr.gameFindingPosition, textAlign: TextAlign.center)
              else ...[
                Caption(tr.learnSpotHint, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                for (var r = 0; r < board.rows.length; r++) _row(board, r),
                const SizedBox(height: 10),
                Caption(
                  tr.liarCaught(_found.length, board.rows.length),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Text(
                  _done
                      ? (board.fits == 1
                            ? tr.learnSpotOnly(board.answer)
                            : tr.learnSpotSure)
                      : switch (_right) {
                          true => tr.liarLessonRight,
                          false => tr.liarLessonWrong,
                          null => tr.learnSpotSure,
                        },
                  key: const ValueKey('spot-say'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: captionSize, color: dim),
                ),
                if (_done) ...[
                  const SizedBox(height: 16),
                  Center(
                    child: FilledButton(
                      key: const ValueKey('spot-next'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(160, 48),
                      ),
                      onPressed: _next,
                      child: Text(tr.learnNewWord),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(SpotBoard board, int r) {
    final row = board.rows[r];
    final found = _found.contains(r);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: LayoutBuilder(
        builder: (context, box) {
          final size = min(56.0, (box.maxWidth - 24) / row.guess.length);
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < row.guess.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                _tile(row, r, i, size, found && row.lie?.at == i),
              ],
            ],
          );
        },
      ),
    );
  }

  /// A tile: a caught lie shows its true colour, with what it said in its
  /// corner.
  Widget _tile(LiarRow row, int r, int i, double size, bool caught) {
    final mark = caught ? row.real[i] : row.shown[i];
    final tile = Semantics(
      button: !caught,
      label: '${row.guess[i]}, ${markWords(mark)}',
      excludeSemantics: true,
      onTap: () => _tap(r, i),
      child: LiarMark(
        said: caught ? row.shown[i] : null,
        caught: true,
        size: size,
        child: MarkTile(
          row.guess[i],
          key: ValueKey('spot-tile-$r-$i'),
          mark: mark,
          size: size,
          seed: tileSeed(row.guess, i),
          onTap: () => _tap(r, i),
        ),
      ),
    );
    if (_wrongAt != (r, i) || Motion.off(context)) return tile;
    return TweenAnimationBuilder<double>(
      key: ValueKey('spot-shake-$_wrongs'),
      tween: Tween(begin: 1, end: 0),
      duration: const Duration(milliseconds: 300),
      builder: (context, t, child) => Transform.translate(
        offset: Offset(sin(t * pi * 4) * 4 * t, 0),
        child: child,
      ),
      child: tile,
    );
  }
}
