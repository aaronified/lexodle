import 'package:flutter/services.dart';

import 'own_letters.dart' show typedLetter;

/// The row a guess is typed into: [length] slots, a cursor, and blanks.
///
/// A blank is a pencil mark, not a letter: `a_ode` records that the second
/// letter is not known yet. It lives only here; a guess can be submitted only
/// when [complete], so a blank never reaches scoring, the word lists or the
/// analysis.
///
/// The cursor is the slot the next letter goes into. Typing fills it and moves
/// on to the next slot that is not a letter (wrapping round to the first one),
/// so after `a_ode` the cursor sits on the blank, ready for the missing letter.
/// When every slot is a letter the cursor parks past the end and typing does
/// nothing until a tile is selected, as a full row always did. Backspace clears
/// the selected slot, or, from an empty one, the slot before it.
///
/// A letter can be locked (a double tap on its tile, again to unlock). A locked
/// letter is not typed over and backspace passes it by; [next] clears the row
/// for the following guess but leaves the locked letters in place.
///
/// Typing passes the locked letters by, so a player who types the whole word,
/// locked letters too, would push every letter after a locked one a slot along
/// (`pudgy` with `p` locked became `ppudg`). The locked letters typing has just
/// passed by are kept: a letter typed next that is the first of them steps
/// over it instead of being written.
class GuessInput {
  GuessInput(this.length) : _slots = List.filled(length, '');

  /// What a blank slot holds (the space bar types it).
  static const blank = ' ';

  final int length;
  final List<String> _slots;
  final Set<int> _locked = {};

  /// Letters locked by the game (lockdown, a letter in the right place): they
  /// cannot be unlocked.
  final Set<int> _fixed = {};
  int _cursor = 0;

  /// The locked slots typing passed by to reach the cursor, in order: typing
  /// the letter of the first steps over it (see [type]).
  final List<int> _passed = [];
  int _lastTap = -1;
  DateTime _lastTapAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// Two taps on one tile closer than this are a double tap.
  static const doubleTap = Duration(milliseconds: 350);

  /// The selected slot, or [length] when the row is full and nothing is.
  int get cursor => _cursor;

  /// Each slot: '' when untouched, [blank], or a letter.
  List<String> get slots => List.unmodifiable(_slots);

  String slot(int i) => _slots[i];

  bool isLetter(int i) => _slots[i].isNotEmpty && _slots[i] != blank;

  bool isLocked(int i) => _locked.contains(i);

  /// Whether the lock on slot [i] is the game's: it cannot be taken off.
  bool isFixed(int i) => _fixed.contains(i);

  bool get hasLocked => _locked.isNotEmpty;

  bool get hasBlank => _slots.contains(blank);

  /// Every slot holds a letter, so the row is a guess that can be submitted.
  bool get complete => List.generate(length, isLetter).every((l) => l);

  /// The guess; meaningful only when [complete].
  String get word => _slots.join();

  /// Types [ch] at the cursor: a letter of [letters], or a blank for a space or
  /// an underscore. Returns the slot written, or -1 when nothing was.
  ///
  /// A letter that is the letter of the next locked slot typing passed by
  /// steps over that slot: nothing is written, and -1 is returned.
  int type(String ch, Set<String> letters) {
    final c = ch == '_' ? blank : typedLetter(ch, letters);
    if (_passed.isNotEmpty) {
      final skip = _passed.first;
      if (isLocked(skip) && _slots[skip] == c) {
        _passed.removeAt(0);
        return -1;
      }
      _passed.clear();
    }
    if (_cursor >= length || (c != blank && !letters.contains(c))) return -1;
    var at = _cursor;
    if (isLocked(at)) {
      at = _nextUnlocked(at);
      if (at < 0) return -1;
    }
    _slots[at] = c;
    _cursor = _nextOpen(at);
    _pass(at);
    return at;
  }

  /// Keeps the locked slots right after [from], up to the cursor, as the ones
  /// typing passed by.
  void _pass(int from) {
    _passed.clear();
    for (var i = from + 1; i < length && i != _cursor && isLocked(i); i++) {
      _passed.add(i);
    }
  }

  /// Clears the selected slot, or from an empty one the slot before it. Returns
  /// the slot cleared, or -1 when there was nothing to clear.
  int back() {
    var at = _cursor;
    if (at >= length || _slots[at].isEmpty || isLocked(at)) at--;
    while (at >= 0 && isLocked(at)) {
      at--;
    }
    if (at < 0) return -1;
    _slots[at] = '';
    _cursor = at;
    _passed.clear();
    return at;
  }

  /// Selects slot [i] (a tap on its tile).
  void select(int i) {
    if (i >= 0 && i < length) _cursor = i;
    _passed.clear();
  }

  /// A tap on tile [i]: selects it, and a second tap on it within [doubleTap]
  /// locks its letter, or unlocks it. Returns whether that was a double tap.
  bool tap(int i, {DateTime? at}) {
    final now = at ?? DateTime.now();
    final again = i == _lastTap && now.difference(_lastTapAt) <= doubleTap;
    select(i);
    if (again) {
      toggleLock(i);
      _lastTap = -1;
    } else {
      _lastTap = i;
      _lastTapAt = now;
    }
    return again;
  }

  /// Locks the letter in slot [i], or unlocks it. A slot with no letter in it
  /// cannot be locked. Returns whether the slot is locked now.
  bool toggleLock(int i) {
    if (i < 0 || i >= length) return false;
    if (_fixed.contains(i)) return true;
    if (_locked.remove(i)) return false;
    if (!isLetter(i)) return false;
    _locked.add(i);
    return true;
  }

  /// Locks each of [letters] (slot, letter) in place of every lock the player
  /// had set: those are dropped (the game's own stay). The letters typed in the
  /// other cells stay, except where a green is placed. The locks are the
  /// player's, so they can be taken off as usual.
  void lockAll(Iterable<(int, String)> letters) {
    // the player's earlier locks go (their letters with them); the letters
    // typed in the open cells stay, but for a cell a green now takes
    for (final i in _locked.where((i) => !_fixed.contains(i)).toList()) {
      _slots[i] = '';
      _locked.remove(i);
    }
    for (final (i, ch) in letters) {
      if (i < 0 || i >= length || _fixed.contains(i)) continue;
      _slots[i] = ch;
      _locked.add(i);
    }
    _cursor = _nextOpen(-1);
    _pass(-1);
    _lastTap = -1;
  }

  /// The row as it stands, to be saved: the slots, the locks (and which are
  /// the game's) and the cursor.
  Map<String, dynamic> toJson() => {
    's': _slots,
    'l': _locked.toList(),
    'f': _fixed.toList(),
    'c': _cursor,
  };

  /// Puts the row back as [toJson] left it; a damaged save is ignored.
  void restore(Map<String, dynamic> j) {
    final s = j['s'];
    if (s is! List || s.length != length) return;
    for (var i = 0; i < length; i++) {
      _slots[i] = s[i] as String;
    }
    _locked
      ..clear()
      ..addAll([for (final i in j['l'] ?? []) i as int]);
    _fixed
      ..clear()
      ..addAll([for (final i in j['f'] ?? []) i as int]);
    _cursor = ((j['c'] as int?) ?? 0).clamp(0, length);
    // a row with nothing typed yet starts as next() leaves it
    _passed.clear();
    final typed = [
      for (var i = 0; i < length; i++)
        if (!isLocked(i) && _slots[i].isNotEmpty) i,
    ];
    if (typed.isEmpty) _pass(-1);
    _lastTap = -1;
  }

  /// Moves the cursor [by] slots (the arrow keys): -1 left, 1 right. It stops
  /// at the ends, and from the parked position left selects the last slot.
  void move(int by) {
    _passed.clear();
    if (_cursor >= length) {
      if (by < 0) _cursor = length - 1;
      return;
    }
    _cursor = (_cursor + by).clamp(0, length - 1);
  }

  /// Empties the row and unlocks everything (a new game).
  void clear() {
    _slots.fillRange(0, length, '');
    _locked.clear();
    _fixed.clear();
    _cursor = 0;
    _passed.clear();
    _lastTap = -1;
  }

  /// Erases the whole row being typed: every letter and every lock the player
  /// set. The game's own locks (a green in lockdown) stay, as they cannot be
  /// taken off. The cursor goes to the first open slot. Returns whether anything
  /// was there.
  bool clearTyped() {
    var any = false;
    for (var i = 0; i < length; i++) {
      if (_fixed.contains(i)) continue;
      if (_slots[i].isNotEmpty) any = true;
      _slots[i] = '';
    }
    if (_locked.any((i) => !_fixed.contains(i))) any = true;
    _locked.removeWhere((i) => !_fixed.contains(i));
    _cursor = _nextOpen(-1);
    _pass(-1);
    _lastTap = -1;
    return any;
  }

  /// Puts each of [letters] (slot, letter) in its place and locks it for good,
  /// then selects the first slot that is open.
  void lockFixed(Iterable<(int, String)> letters) {
    for (final (i, ch) in letters) {
      if (i < 0 || i >= length) continue;
      _slots[i] = ch;
      _locked.add(i);
      _fixed.add(i);
    }
    _cursor = _nextOpen(-1);
    _pass(-1);
  }

  /// Empties the row for the next guess, keeping the locked letters.
  void next() {
    for (var i = 0; i < length; i++) {
      if (!isLocked(i)) _slots[i] = '';
    }
    _cursor = _nextOpen(-1);
    _pass(-1);
    _lastTap = -1;
  }

  /// Puts a whole word in, as the solver's "use this" does.
  void setWord(String word) {
    _locked.clear();
    _fixed.clear();
    for (var i = 0; i < length; i++) {
      _slots[i] = i < word.length ? word[i] : '';
    }
    _cursor = _nextOpen(-1);
    _passed.clear();
  }

  /// The first slot after [from] that is not a letter, else the first anywhere,
  /// else [length] (the row is full).
  int _nextOpen(int from) {
    for (var i = from + 1; i < length; i++) {
      if (!isLetter(i)) return i;
    }
    for (var i = 0; i <= from && i < length; i++) {
      if (!isLetter(i)) return i;
    }
    return length;
  }

  /// The first unlocked slot after [from], wrapping round, else -1.
  int _nextUnlocked(int from) {
    for (var k = 1; k <= length; k++) {
      final i = (from + k) % length;
      if (!isLocked(i)) return i;
    }
    return -1;
  }
}

/// Tells a tap of the shift key from shift held to type a capital: it is a tap
/// when no other key went down between shift going down and coming up. A tap
/// locks or unlocks the letter under the cursor. [ShiftTap.ctrl] does the same
/// for the control key.
class ShiftTap {
  ShiftTap() : _keys = _shiftKeys;
  ShiftTap.ctrl() : _keys = _ctrlKeys;

  static final _shiftKeys = {
    LogicalKeyboardKey.shiftLeft,
    LogicalKeyboardKey.shiftRight,
  };
  static final _ctrlKeys = {
    LogicalKeyboardKey.controlLeft,
    LogicalKeyboardKey.controlRight,
  };

  final Set<LogicalKeyboardKey> _keys;
  bool _clean = false;

  static bool isShift(KeyEvent e) => _shiftKeys.contains(e.logicalKey);

  /// Whether [e] completes a tap of the key.
  bool tapped(KeyEvent e) {
    if (_keys.contains(e.logicalKey)) {
      if (e is KeyDownEvent) _clean = true;
      if (e is KeyUpEvent) {
        final tap = _clean;
        _clean = false;
        return tap;
      }
    } else if (e is KeyDownEvent) {
      _clean = false;
    }
    return false;
  }
}
