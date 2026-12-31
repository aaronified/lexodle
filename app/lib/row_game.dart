import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';

import 'app_log.dart';
import 'celebration.dart' show HopTile;
import 'daily.dart';
import 'daily_intro.dart';
import 'flip_reveal.dart';
import 'follow_row.dart';
import 'gesture_tips.dart';
import 'guess_input.dart';
import 'haptics.dart';
import 'keyboard.dart';
import 'l10n/tr.dart';
import 'logic.dart';
import 'main.dart';
import 'modes.dart';
import 'motion.dart';
import 'reignite.dart';
import 'screen_awake.dart';
import 'sounds.dart';
import 'swipe_clear.dart';
import 'tiles/look.dart';
import 'tiles/still.dart';
import 'today_page.dart' show nextDailyOf, openNextDaily;
import 'ui.dart';
import 'ui_kit.dart' show BoardFloat;
import 'words.dart';

/// What the screens of liar and blitz (and their lessons) have in common: a
/// column of rows, a guess typed into the last of them, the keys, and the feel
/// of it all (the flip of a guess made, the shake of one refused). What a guess
/// does is the page's own ([playWord]).
mixin RowGame<T extends StatefulWidget>
    on State<T>, TickerProviderStateMixin<T> {
  WordBank get bank;
  int get length;

  /// Whether a letter can be typed now.
  bool get canType;

  /// The guesses that cannot be made again.
  Iterable<String> get spentWords;

  /// The word being guessed: a guess typed without its accents is given them.
  String get hiddenWord;

  /// Every word being guessed, where there are several at once.
  Iterable<String> get hiddenWords => [hiddenWord];

  /// A word that is not in the list was entered: true when the page has dealt
  /// with it (a lockdown takes a heart), and it is refused with no more said.
  bool refuseUnknown(String word) => false;

  /// Whether a typed word that is not in the list goes red before it is entered.
  bool get tellsUnknown => true;

  /// Plays [word], a word of the list, whole and not spent.
  void playWord(String word);

  /// A letter was typed.
  void onTyped() {}

  /// Keeps the game as it stands.
  void saveGame() {}

  late final letters = bank.letters(length);
  late final input = GuessInput(length);
  final focus = FocusNode();
  final boardScroll = ScrollController();
  final flip = RowFlip();
  final _shift = ShiftTap();
  late final follower = RowFollower(boardScroll);
  late final AnimationController _nudge = AnimationController(
    vsync: this,
    duration: Motion.nudge,
  );

  /// The height of what floats over the foot of the board.
  double floatHeight = BoardFloat.room;
  final rowKeys = <int, GlobalKey>{};

  /// The line in the place of the status, asked when shown so it follows the
  /// language.
  String Function()? message;

  @override
  void initState() {
    super.initState();
    unawaited(Sounds.hold(tileLook.reveals));
  }

  @override
  void dispose() {
    follower.dispose();
    boardScroll.dispose();
    _nudge.dispose();
    flip.stop();
    focus.dispose();
    super.dispose();
  }

  // --- typing ---

  void typeLetter(String ch) {
    if (!canType) return;
    ScreenAwake.poke();
    onTyped();
    setState(() {
      if (input.type(ch, letters) >= 0) message = null;
    });
    saveGame();
  }

  void eraseLetter() {
    if (!canType) return;
    ScreenAwake.poke();
    setState(() {
      if (input.back() >= 0) message = null;
    });
    saveGame();
  }

  void clearRow() {
    if (!canType) return;
    setState(() {
      if (input.clearTyped()) Haptics.fire(Haptic.erase);
    });
    saveGame();
  }

  void moveCursor(int by) {
    if (!canType) return;
    setState(() => input.move(by));
    saveGame();
  }

  void _toggleLockAtCursor() {
    if (!canType) return;
    setState(() => input.toggleLock(input.cursor));
    Haptics.lockToggled(locked: input.isLocked(input.cursor));
    saveGame();
  }

  void selectTile(int i) {
    if (!canType) return;
    setState(() {
      // a second tap on a tile locks its letter, or lets it go
      if (input.tap(i)) {
        Haptics.lockToggled(locked: input.isLocked(i));
        appState.gestureUsed(Gesture.lockTile);
      }
    });
    saveGame();
  }

  String get _typedWord => bank.resolve(input.word, answers: hiddenWords);

  /// Whether the word typed is not in the list: its tiles go red, as the enter
  /// that follows will refuse it.
  bool get _typedUnknown {
    try {
      if (!canType || !tellsUnknown || !input.complete) return false;
      final word = _typedWord;
      return !spentWords.contains(word) &&
          (!bank.valid.contains(word) || bank.added.contains(word));
    } catch (e) {
      appLog.w('rows', 'could not check the typed word ${e.runtimeType}');
      return false;
    }
  }

  void _refuse(String Function() why) {
    Haptics.fire(Haptic.reject);
    Sounds.reject();
    if (!Motion.off(context)) _nudge.forward(from: 0);
    setState(() => message = why);
  }

  void submitWord() {
    if (!canType) return;
    ScreenAwake.poke();
    if (!input.complete) {
      _refuse(
        input.hasBlank
            ? () => tr.gameFillBlanks
            : () => tr.gameNeedLetters(length),
      );
      return;
    }
    final word = _typedWord;
    if (spentWords.contains(word)) {
      _refuse(() => tr.gameAlreadyGuessed);
    } else if (!bank.valid.contains(word)) {
      if (refuseUnknown(word)) {
        if (!Motion.off(context)) _nudge.forward(from: 0);
        return;
      }
      _refuse(() => tr.gameNotInWordList);
    } else {
      message = null;
      playWord(word);
    }
  }

  KeyEventResult onKey(FocusNode _, KeyEvent e) {
    if (_shift.tapped(e)) {
      _toggleLockAtCursor();
      return KeyEventResult.handled;
    }
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final hw = HardwareKeyboard.instance;
    if (hw.isControlPressed || hw.isMetaPressed) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.enter) {
      submitWord();
    } else if (k == LogicalKeyboardKey.backspace ||
        k == LogicalKeyboardKey.delete) {
      hw.isShiftPressed ? clearRow() : eraseLetter();
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      moveCursor(-1);
    } else if (k == LogicalKeyboardKey.arrowRight) {
      moveCursor(1);
    } else if (e.character != null) {
      typeLetter(e.character!.toLowerCase());
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // --- the rows ---

  /// Turns row [r], whose guess has just been made; [done] when the last tile
  /// is round.
  void startFlip(int r, {required VoidCallback done}) {
    flip.stop();
    // with nothing to turn the row is shown at once, with one sound for it
    if (Motion.off(context)) {
      Sounds.tile();
      done();
      return;
    }
    flip.start(
      r,
      length,
      onChange: () {
        if (!mounted) return;
        // (a styled tile sounds for itself, see FlipReveal)
        if (flip.running && tileLook.bare) Sounds.tile();
        if (flip.running) return;
        setState(() {});
        done();
      },
    );
  }

  /// Row [r] of the board, its tiles [tile] wide and [gap] apart.
  /// [seed] and [over] are asked for each tile; [actions] are what a screen
  /// reader can do to the row. Where there are several boards [board] says which
  /// one's row it is (its key is [rowKey]).
  Widget gameRow(
    int r, {
    int board = 0,
    bool squished = false,
    required double tile,
    required double gap,
    required String Function(int i) letter,
    required Mark? Function(int i) mark,
    required int Function(int i) seed,
    required bool typing,
    String? label,
    Map<CustomSemanticsAction, VoidCallback>? actions,
    Animation<double>? hop,
    void Function(int i)? onTap,
    Mark? Function(int i)? said,
    bool Function(int i)? wrong,
    Widget Function(int i, Mark? said, Widget tile)? over,
    bool sounding = false,
  }) {
    final turning = r == flip.row;
    final bad = typing && _typedUnknown;
    Widget one(int i) {
      final face = LetterPop(
        letter: typing ? letter(i) : '',
        child: FlipReveal(
          value: mark(i),
          delay: turning ? Flips.delayOf(i, length) : Duration.zero,
          duration: turning ? Flips.tile : Flips.quick,
          epoch: flip.epoch,
          markOf: (v) => v as Mark?,
          sounding: turning || sounding,
          builder: (context, v) => MarkTile(
            letter(i),
            key: ValueKey(board == 0 ? 'tile-$r-$i' : 'tile-$board-$r-$i'),
            seed: seed(i),
            mark: v as Mark?,
            size: tile,
            bad: bad,
            wrong: wrong?.call(i) ?? false,
            cursor: typing && i == input.cursor,
            locked: typing && input.isLocked(i),
            fixed: typing && input.isFixed(i),
            squished: squished && !typing,
            onTap: typing
                ? () => selectTile(i)
                : onTap == null
                ? null
                : () => onTap(i),
          ),
        ),
      );
      return HopTile(
        hop: hop,
        index: i,
        count: length,
        child: over == null ? face : over(i, said?.call(i), face),
      );
    }

    return Padding(
      key: rowKeys.putIfAbsent(rowKey(board, r), GlobalKey.new),
      padding: EdgeInsets.only(bottom: gap),
      // one stop of a screen reader, as a SpokenRow, with its actions
      child: Semantics(
        container: label != null,
        label: label,
        customSemanticsActions: actions,
        excludeSemantics: true,
        child: SwipeClear(
          onClear: typing
              ? () {
                  clearRow();
                  appState.gestureUsed(Gesture.swipeClear);
                }
              : null,
          child: AnimatedBuilder(
            animation: _nudge,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < length; i++) ...[
                  if (i > 0) SizedBox(width: gap),
                  one(i),
                ],
              ],
            ),
            builder: (context, child) {
              final t = typing ? _nudge.value : 0.0;
              return Transform.translate(
                offset: Offset(sin(t * pi * 4) * 4 * (1 - t), 0),
                child: child,
              );
            },
          ),
        ),
      ),
    );
  }

  /// The key in [rowKeys] of row [r] of a board.
  static int rowKey(int board, int r) => board * 1000 + r;

  /// The board: [children] in a column that scrolls, the row being typed
  /// ([row], or [rows] of several boards by their [rowKey]) kept in view above
  /// what floats over its foot. [foot] is the room
  /// left under the last row.
  Widget rowBoard({
    required List<Widget> children,
    required int row,
    required double foot,
    required double cover,
    List<int>? rows,
  }) => LayoutBuilder(
    builder: (context, box) {
      follower.follow(
        (row, input.slots.join(','), cover, box.maxHeight, canType),
        rows: () => [
          if (canType)
            for (final r in rows ?? [row]) rowKeys[r],
        ],
        cover: cover,
        animate: !Motion.off(context),
      );
      return SingleChildScrollView(
        key: const ValueKey('boards-scroll'),
        controller: boardScroll,
        padding: EdgeInsets.fromLTRB(11, 8, 11, 8 + foot),
        child: StillBoards(
          child: Center(child: Column(children: children)),
        ),
      );
    },
  );

  Widget rowKeyboard({
    required Map<String, Mark> marks,
    Map<String, List<Mark?>> split = const {},
    bool halves = false,
    Map<String, Mark> splits = const {},
    void Function(String ch)? onInfo,
  }) => LetterKeyboard(
    letters: letters,
    popups: canType,
    marks: marks,
    quadMarks: split,
    halves: halves,
    splits: splits,
    onInfo: onInfo,
    onLetter: typeLetter,
    onBlank: () => typeLetter(GuessInput.blank),
    onCursor: (by) {
      moveCursor(by);
      appState.gestureUsed(Gesture.spaceDrag);
    },
    onEnter: submitWord,
    onBack: eraseLetter,
  );

  /// The page around a board: what floats over its foot, the keys, and the end
  /// panel once there is one ([panel]).
  Widget rowPage({
    required PreferredSizeWidget bar,
    required Widget board,
    required Widget? floating,
    required Widget? keyboard,
    required Widget? panel,
    VoidCallback? onTouch,
    double maxWidth = 480,
  }) => Focus(
    focusNode: focus,
    autofocus: true,
    onKeyEvent: onKey,
    child: Scaffold(
      appBar: bar,
      body: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => onTouch?.call(),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: Stack(
                children: [
                  Column(
                    children: [
                      Expanded(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            board,
                            if (floating != null)
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                child: RepaintBoundary(child: floating),
                              ),
                          ],
                        ),
                      ),
                      ?keyboard,
                      const SizedBox(height: 12),
                    ],
                  ),
                  if (panel != null) Positioned.fill(child: panel),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  void setFloatHeight(double h) {
    if (mounted && (h - floatHeight).abs() > .5) {
      setState(() => floatHeight = h);
    }
  }

  // --- the daily ---

  /// Asks about a broken streak and shows the one-time introduction, before
  /// today's daily of [mode] ([date]) starts.
  void introduceDaily(GameMode mode, String date) {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      void refocus() {
        try {
          if (mounted) focus.requestFocus();
        } catch (e) {
          appLog.w('game', 'could not refocus: ${e.runtimeType}');
        }
      }

      await maybeShowReignite(context, mode, date, onClosed: refocus);
      if (!mounted) return;
      await maybeShowDailyIntro(context, mode, onClosed: refocus);
    });
  }

  /// The way on from today's daily of [mode] to the next one not done, or null.
  Widget? nextDailyButton(GameMode mode) {
    try {
      final next = nextDailyOf(appState.lang, dailyDate(), except: mode);
      if (next == null) return null;
      return KeyedSubtree(
        key: const ValueKey('next-daily'),
        child: smallButton(
          tr.gameNextDaily,
          () => openNextDaily(context, next),
        ),
      );
    } catch (e) {
      appLog.w('daily', 'could not find the next daily: ${e.runtimeType}');
      return null;
    }
  }

  Widget smallButton(String label, VoidCallback onPressed, {Key? key}) =>
      OutlinedButton(
        key: key,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 36),
          padding: const EdgeInsets.symmetric(horizontal: 14),
        ),
        onPressed: onPressed,
        child: Text(label),
      );

  /// The sections of an end panel, each under a rule.
  List<Widget> ruled(Iterable<Widget> sections) => [
    for (final section in sections) ...[
      const SizedBox(height: 10),
      const Divider(),
      const SizedBox(height: 10),
      section,
    ],
    const SizedBox(height: 12),
  ];
}
