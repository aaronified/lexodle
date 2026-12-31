import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_log.dart';
import 'daily.dart';
import 'diy_controls.dart';
import 'equations.dart';
import 'game.dart';
import 'geography.dart';
import 'home.dart' show HomePage;
import 'l10n/tr.dart';
import 'language_sheet.dart';
import 'keyboard.dart';
import 'main.dart';
import 'modes.dart';
import 'multi_game.dart';
import 'own_letters.dart' show alphabetOf, typedLetter;
import 'puzzle.dart';
import 'link_gate.dart' show keepSender, linkGamePage;
import 'share_link.dart';
import 'routes.dart';
import 'share_text.dart';
import 'typing_keys.dart';
import 'settings_button.dart';
import 'tonal.dart';
import 'ui.dart';
import 'ui_kit.dart' show DotSlider;
import 'words.dart';

/// A wordle of one's own: the word, the language and the tries, in a link.
///
/// Each letter is four digits, so a word of any language reverses (a letter is
/// its code point times a prime, shifted by its place so a repeated letter
/// looks different, modulo 10,000). It is a disguise, not a secret.
/// `https://…/lexodle/#/diy?l=en&t=6&w=<digits>`. Whoever opens it plays the
/// word as an ordinary scored game, once (see link_gate.dart); for its maker,
/// on the phone it was made on, it is listed in the history as not scored, and
/// nothing else counts.
const _mul = 7919, _shift = 2713, _offset = 4093;

/// The tries a made wordle can have, hardest first.
const diyTries = [4, 5, 6, 8, 10, 12];

/// The word lengths a made wordle can have: those the languages have lists
/// for, so that guesses can be checked.
const diyLengths = [4, 5, 6, 7, 8];

int _modInverse(int a, int m) {
  for (var x = 1; x < m; x++) {
    if (a * x % m == 1) return x;
  }
  return 1;
}

final _inverse = _modInverse(_mul, 10000);

String diyEncode(String word) => [
  for (var i = 0; i < word.runes.length; i++)
    (((word.runes.elementAt(i) * _mul + i * _shift + _offset) % 10000 + 10000) %
            10000)
        .toString()
        .padLeft(4, '0'),
].join();

/// The word of [digits], or null when they are not four digits a letter.
String? diyDecode(String digits) {
  if (digits.isEmpty || digits.length % 4 != 0) return null;
  if (!RegExp(r'^\d+$').hasMatch(digits)) return null;
  final out = StringBuffer();
  for (var i = 0; i < digits.length ~/ 4; i++) {
    final n = int.parse(digits.substring(i * 4, i * 4 + 4));
    final code =
        ((((n - i * _shift - _offset) % 10000) + 10000) % 10000 * _inverse) %
        10000;
    out.writeCharCode(code);
  }
  return out.toString();
}

/// The modes a made puzzle can be in: every one with an answer someone can
/// make up. Not the mastermind, which has none (its word is not chosen).
bool diyApplies(GameMode m) => m != GameMode.mastermind && !m.added;

/// The tries a made quartet or relay race can have.
const diyMultiTries = [7, 9, 10, 12, 14];

/// The lengths of a made equation.
const diyEquationLengths = equationLengths;

/// The time limits a made puzzle can have, in seconds; none is unlimited.
const diyLimits = [60, 300];

/// A made puzzle: its mode, language, words and tries (and, in lockdown, hearts),
/// its time limit (null: none) and the draw its scores are worked under.
class DiyPuzzle {
  DiyPuzzle(
    this.lang,
    String word,
    this.tries, {
    this.mode = GameMode.classic,
    List<String>? words,
    this.hearts,
    this.limit,
    Draw? draw,
  }) : words = words ?? [word],
       draw = draw ?? Draw.equal;

  final String lang;
  final GameMode mode;

  /// One word (one equation, one place), or four for a quartet or a relay race.
  final List<String> words;
  final int tries;

  /// The hearts of a lockdown puzzle; null for every other mode.
  final int? hearts;

  /// The time to win in; null for no limit.
  final Duration? limit;

  /// The draw of the answer, for the scores: equal when a link says nothing, as
  /// every link did before it had one.
  final Draw draw;

  String get word => words.first;

  String get link =>
      '$puzzleBase#${Routes.diy}?l=$lang'
      '${mode == GameMode.classic ? '' : '&m=${mode.name}'}'
      '&t=$tries${hearts == null ? '' : '&h=$hearts'}'
      '${limit == null ? '' : '&cd=${limit!.inSeconds}'}'
      '${switch (draw) {
        Draw.frequency => '&d=f',
        Draw.equal => '',
        Draw.sigmoid => '&d=s',
      }}'
      '&w=${words.map(diyEncode).join('.')}';

  /// The puzzle a link names, or null when it names none. A link without a mode
  /// is a classic one, as every link was before the other modes had one; one
  /// without a limit or a draw has no limit and equal chances.
  static DiyPuzzle? parse(Uri uri) {
    final q = uri.queryParameters;
    final lang = q['l'], t = int.tryParse(q['t'] ?? '');
    if (lang == null || !RegExp(r'^[a-z]{2,3}$').hasMatch(lang)) return null;
    if (t == null || t < 1 || t > 20) return null;
    final modes = GameMode.standard.where(
      (m) => m.name == (q['m'] ?? GameMode.classic.name),
    );
    if (modes.isEmpty || !diyApplies(modes.first)) return null;
    final mode = modes.first;
    final words = <String>[];
    for (final d in (q['w'] ?? '').split('.')) {
      final w = diyDecode(d);
      if (w == null) return null;
      words.add(w);
    }
    if (words.length != mode.boards) return null;
    if (words.any((w) => w.length != words.first.length)) return null;
    final n = words.first.length;
    switch (mode) {
      case GameMode.equations:
        if (!diyEquationLengths.contains(n)) return null;
        // (by the widest rules there have been: a link made on an earlier day
        // still opens)
        if (words.any(
          (w) => equationProblem(w, date: dailyEquationZeroFrom) != null,
        )) {
          return null;
        }
      case GameMode.themed:
        if (n < 3 || n > 40) return null;
      default:
        if (!diyLengths.contains(n)) return null;
    }
    int? hearts;
    if (mode == GameMode.lockdown) {
      hearts = int.tryParse(q['h'] ?? '');
      if (hearts == null || !lockdownHearts.any((h) => h.$2 == hearts)) {
        return null;
      }
    }
    // a limit or a draw this version does not know is left out, not refused
    final cd = int.tryParse(q['cd'] ?? '');
    return DiyPuzzle(
      lang,
      words.first,
      t,
      mode: mode,
      words: words,
      hearts: hearts,
      limit: cd != null && diyLimits.contains(cd)
          ? Duration(seconds: cd)
          : null,
      draw: switch (q['d']) {
        'f' => Draw.frequency,
        's' => Draw.sigmoid,
        'e' => Draw.equal,
        _ => null,
      },
    );
  }
}

/// The boards a made puzzle can have.
enum DiyBoard {
  classic(1),
  quartet(4),
  relay(4);

  const DiyBoard(this.boards);
  final int boards;

  String get label => switch (this) {
    classic => tr.gameClassic,
    quartet => tr.gameQuartet,
    relay => tr.gameRelay,
  };
}

/// The page that makes a puzzle: the language, swipers for its board, rules,
/// timer and source, sliders for its length, tries and hearts, then its word
/// (or four, or a place). Creating it copies the link and shows it in a dialog.
class DiyPage extends StatefulWidget {
  const DiyPage({super.key});

  @override
  State<DiyPage> createState() => _DiyPageState();
}

class _DiyPageState extends State<DiyPage> {
  List<Language> _langs = WordBank.loadedLanguages ?? const [];
  DiyBoard _board = DiyBoard.classic;
  bool _lockdown = false;
  int? _seconds;
  bool _geography = false;
  String _lang = appState.lang;
  late List<String> _words = List.filled(_board.boards, '');
  int _active = 0;
  int _length = _defaultLength;
  int _tries = 6;
  int _hearts = appState.hearts;
  WordBank? _placeBank;
  WordBank? _bank;

  /// One key a word row of the list has, to scroll the row being typed into
  /// view above the keyboard: four, the most a board has.
  final _rowKeys = [for (var i = 0; i < 4; i++) GlobalKey()];

  /// The mode the pills make.
  GameMode get _mode => _geography
      ? GameMode.themed
      : _lockdown
      ? GameMode.lockdown
      : switch (_board) {
          DiyBoard.quartet => GameMode.quartet,
          DiyBoard.relay => GameMode.relay,
          DiyBoard.classic => GameMode.classic,
        };
  bool get _places => _geography;

  static const _defaultLength = 5;

  /// The lengths the board can have: those of the places for geography once
  /// they are read, else those of the word lists.
  List<int> get _lengths {
    if (_places && Geography.counts.isNotEmpty) {
      return Geography.counts.keys.toList()..sort();
    }
    return diyLengths;
  }

  /// [n] if the source has it, else the default (or the shortest).
  int _legal(int n) {
    final l = _lengths;
    if (l.contains(n)) return n;
    return l.contains(_defaultLength) ? _defaultLength : l.first;
  }

  @override
  void initState() {
    super.initState();
    if (_langs.isEmpty) {
      WordBank.languages().then(
        (l) {
          if (mounted) setState(() => _langs = l);
        },
        onError: (Object e) =>
            appLog.w('diy', 'could not read the languages: ${e.runtimeType}'),
      );
    }
  }

  Language? get _language {
    for (final l in _langs) {
      if (l.code == _lang) return l;
    }
    return _langs.isEmpty ? null : _langs.first;
  }

  Set<String> get _letters {
    if (_places) {
      return {for (final c in 'abcdefghijklmnopqrstuvwxyz'.split('')) c};
    }
    final lang = _language;
    if (lang == null) return {};
    // the language's letters: those of the words of its lists (see the
    // keyboard of a game), from the bank when it has been read
    final bank = _bank;
    return bank == null
        ? alphabetOf(lang.code)
        : {for (final n in diyLengths) ...bank.letters(n)};
  }

  Future<void> _loadBank() async {
    final lang = _language;
    if (lang == null || _places) return;
    try {
      final bank = await WordBank.load(lang);
      if (mounted && lang.code == _lang) setState(() => _bank = bank);
    } catch (e) {
      appLog.w('diy', 'could not read the word list: ${e.runtimeType}');
    }
  }

  Future<void> _loadPlaces() async {
    try {
      final l = await WordBank.languages();
      final b = await Geography.load(l.firstWhere((x) => x.code == 'en'));
      if (mounted && _geography) {
        setState(() {
          _placeBank = b;
          _length = _legal(_length);
        });
      }
    } catch (e) {
      appLog.w('diy', 'could not read the places: ${e.runtimeType}');
    }
  }

  int get _maxLength => _length;

  /// Applies a change of the pills: a different board or source starts the
  /// words afresh (their number, their letters and their tries differ).
  void _change({
    DiyBoard? board,
    bool? lockdown,
    bool? geography,
    String? lang,
  }) {
    final before = (_board, _geography);
    setState(() {
      _board = board ?? _board;
      _lockdown = lockdown ?? _lockdown;
      _geography = geography ?? _geography;
      if (lang != null && lang != _lang) {
        _lang = lang;
        _bank = null;
        for (var i = 0; i < _words.length; i++) {
          _words[i] = '';
        }
      }
      if (before != (_board, _geography)) {
        _words = List.filled(_places ? 1 : _board.boards, '');
        _active = 0;
        _tries = switch (_board) {
          DiyBoard.quartet => 9,
          DiyBoard.relay => 10,
          DiyBoard.classic => 6,
        };
        _bank = null;
        _length = _legal(_length);
      }
    });
    if (_geography && _placeBank == null) _loadPlaces();
    if (!_geography) _loadBank();
  }

  void _pickLength(int n) {
    if (n == _length) return;
    setState(() {
      _length = n;
      for (var i = 0; i < _words.length; i++) {
        if (_words[i].length != n) _words[i] = '';
      }
    });
  }

  void _pickBoard(DiyBoard b) {
    if (b == _board) return;
    if (_lockdown && b != DiyBoard.classic) {
      _toast(tr.gameOneBoardLockdown);
    } else if (_geography && b != DiyBoard.classic) {
      _toast(tr.gameOneBoardGeography);
    }
    _change(
      board: b,
      lockdown: b == DiyBoard.classic ? null : false,
      geography: b == DiyBoard.classic ? null : false,
    );
  }

  void _pickRules(bool lockdown) {
    if (lockdown == _lockdown) return;
    if (lockdown && _board != DiyBoard.classic) {
      _toast(
        _board == DiyBoard.quartet
            ? tr.gameNoQuartetLockdown
            : tr.gameNoRelayLockdown,
      );
      return;
    }
    if (lockdown && _geography) _toast(tr.gameOneBoardGeography);
    _change(lockdown: lockdown, geography: lockdown ? false : null);
  }

  void _pickSource(bool geography) {
    if (geography == _geography) return;
    if (geography) {
      if (_lang != 'en') {
        _toast(tr.gameGeographyEnglish);
        return;
      }
      if (_board != DiyBoard.classic || _lockdown) {
        _toast(tr.gameOneBoardGeography);
        return;
      }
    }
    _change(geography: geography);
  }

  Future<bool> _copy(String link) async {
    try {
      await Clipboard.setData(ClipboardData(text: link));
      return true;
    } catch (e) {
      appLog.w('diy', 'could not copy the link: ${e.runtimeType}');
      return false;
    }
  }

  void _toast(String text) {
    try {
      showToast(context, text);
    } catch (e) {
      appLog.w('diy', 'could not show a toast: ${e.runtimeType}');
    }
  }

  Future<void> _pickLanguage() async {
    try {
      final code = await showLanguageSheet(
        context,
        langs: _langs,
        current: _lang,
      );
      if (!mounted || code == null || code == _lang) return;
      if (_geography && code != 'en') {
        _toast(tr.gameGeographyEnglish);
        _change(lang: code, geography: false);
      } else {
        _change(lang: code);
      }
    } catch (e) {
      appLog.w('diy', 'could not pick the language: ${e.runtimeType}');
    }
  }

  void _type(String ch) {
    final w = _words[_active];
    if (w.length >= _maxLength) return;
    setState(() {
      _words[_active] = w + typedLetter(ch, _letters);
    });
    _showActive();
  }

  /// Shift and backspace (or a swipe) clear the word being made.
  void _clearWord() {
    if (_words[_active].isEmpty) return;
    setState(() {
      _words[_active] = '';
    });
    _showActive();
  }

  /// Makes word [b] the one typed in, and scrolls it into view.
  void _activate(int b) {
    setState(() => _active = b);
    _showActive();
  }

  /// Scrolls the word being typed above the keyboard, once the frame is drawn.
  void _showActive() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        final row = _rowKeys[_active].currentContext;
        if (row != null) Scrollable.ensureVisible(row);
      } catch (e) {
        appLog.w('diy', 'could not show the word: ${e.runtimeType}');
      }
    });
  }

  late final _keys = TypingKeys(
    submit: _make,
    back: _back,
    clearRow: _clearWord,
    // a word here is made by adding to its end: there is no cursor to move
    move: (_) {},
    type: _type,
  );

  void _back() {
    final w = _words[_active];
    if (w.isEmpty) return;
    setState(() {
      _words[_active] = w.substring(0, w.length - 1);
    });
    _showActive();
  }

  /// What is wrong with word [i], in a few words, or null when it is fine.
  String? _problem(int i) {
    final w = _words[i];
    if (w.isEmpty) return null;
    if (_places) {
      final b = _placeBank;
      if (b != null && w.length >= 3 && !b.valid.contains(w)) {
        return tr.gameNotAPlaceOfList;
      }
      return null;
    }
    // a word nobody can guess makes no puzzle: it must be in the word list
    final bank = _bank;
    if (bank != null && w.length == _length && !bank.valid.contains(w)) {
      return tr.gameNotInWordList;
    }
    return null;
  }

  bool get _ready {
    for (var i = 0; i < _words.length; i++) {
      if (_words[i].length != _length) return false;
      if (_problem(i) != null) return false;
    }
    return _places ? _placeBank != null : _bank != null;
  }

  /// Makes the link, copies it to the clipboard and shows it in a dialog.
  Future<void> _make() async {
    if (!_ready) return;
    try {
      final made = DiyPuzzle(
        _lang,
        _words.first,
        _tries,
        mode: _mode,
        words: List.of(_words),
        hearts: _mode == GameMode.lockdown ? _hearts : null,
        limit: _seconds == null ? null : Duration(seconds: _seconds!),
      );
      final link = made.link;
      // its maker knows the word: opened here, it is not scored
      appState.addMadePuzzle(
        wordsGameKey(
          made.lang,
          made.mode,
          length: made.word.length,
          tries: made.tries,
          answers: made.words,
        ),
      );
      await _copy(link);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => _LinkDialog(link: link),
      );
    } catch (e) {
      appLog.w('diy', 'could not make the link: ${e.runtimeType}');
    }
  }

  /// What a made puzzle of this mode is called.
  String get _yours => _places
      ? tr.gameYourPlace
      : _board.boards > 1
      ? tr.gameYourWords
      : tr.gameYourWord;

  /// What a number of hearts is called; [name] is the name in [lockdownHearts].
  String _heartName(int hearts, String name) => switch (hearts) {
    10 => tr.gameEasy,
    7 => tr.gameNormal,
    5 => tr.gameHard,
    3 => tr.gameBrutal,
    1 => tr.gameSuddenDeath,
    _ => name,
  };

  List<(int, String, String)> get _triesItems {
    if (_board != DiyBoard.classic) {
      return [for (final t in diyMultiTries) (t, '$t', '')];
    }
    return [
      for (final t in diyTries)
        (
          t,
          '$t',
          switch (t) {
            4 => tr.gameHard,
            5 => '',
            6 => tr.gameNormal,
            8 => tr.gameEasy,
            10 => tr.gameEasier,
            _ => tr.gameEasiest,
          },
        ),
    ];
  }

  /// A word's tiles, 38 across at radius 3, with the game tile's edges: an
  /// empty slot a 1 px line (at half strength in a word not being typed), a
  /// letter a 1.5 px faint edge, the cursor a 2 px ink edge with its glow, and
  /// a word not in the list red, its letters and edges.
  Widget _tiles(ColorScheme c, int b) {
    final w = _words[b];
    final shown = _length;
    final on = b == _active;
    final tones = tonesOf(context);
    final dark = c.brightness == Brightness.dark;
    final bad = _problem(b) != null;
    return InkWell(
      key: ValueKey('diy-word-$b'),
      onTap: () => _activate(b),
      child: Padding(
        key: _rowKeys[b],
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            for (var i = 0; i < shown; i++)
              Builder(
                builder: (context) {
                  final cursor = on && i == w.length;
                  final letter = i < w.length;
                  final red = bad && letter;
                  final (Color edge, double width) = cursor
                      ? (c.onSurface, 2)
                      : red
                      ? (c.error, 1.5)
                      : letter
                      ? (tones.faint, 1.5)
                      : (on ? tones.line : tones.line.withValues(alpha: .5), 1);
                  return Container(
                    key: ValueKey(b == 0 ? 'diy-tile-$i' : 'diy-tile-$b-$i'),
                    width: 38,
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border.all(color: edge, width: width),
                      borderRadius: BorderRadius.circular(3),
                      boxShadow: cursor
                          ? [
                              BoxShadow(
                                color: c.onSurface.withValues(
                                  alpha: dark ? .38 : .24,
                                ),
                                blurRadius: dark ? 6 : 5,
                              ),
                            ]
                          : null,
                    ),
                    child: Text(
                      letter ? faceOf(w[i]) : '',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: red ? c.error : null,
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  /// Two choosers side by side, or, where a value of large text does not fit
  /// half the width, one under the other, so none lies over its neighbour.
  Widget _pair(SwipeChoice<dynamic> a, SwipeChoice<dynamic> b) => LayoutBuilder(
    builder: (context, box) {
      const value = TextStyle(fontSize: 14, fontWeight: FontWeight.bold);
      // half the row, less a chevron at each side of the box
      final slot = (box.maxWidth - 10) / 2 - 76;
      final stacked =
          largerText(context) &&
          [a, b].any(
            (c) => c.items.any((i) => lineWidth(context, i.$2, value) > slot),
          );
      if (stacked) {
        return Column(children: [a, const SizedBox(height: 12), b]);
      }
      return Row(
        children: [
          Expanded(child: a),
          const SizedBox(width: 10),
          Expanded(child: b),
        ],
      );
    },
  );

  Widget _languageBox(Language? lang) => KeyedSubtree(
    key: const ValueKey('diy-language'),
    child: DropdownBox(
      title: tr.gameLanguage,
      filled: true,
      onTap: () {
        if (lang != null) _pickLanguage();
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (lang != null) ...[
            FlagBadge(lang.flag, size: 16),
            const SizedBox(width: 8),
          ],
          Text(_lang),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final dim = c.onSurface.withValues(alpha: dimAlpha);
    final lang = _language;
    if (_bank == null && lang != null && !_places) _loadBank();
    final problem = _problem(_active);
    // at large text a long title takes two lines in a taller bar, rather than
    // being cut off: the bar's width less the back arrow, the cog and margins
    final titleRoom =
        MediaQuery.sizeOf(context).width -
        (Navigator.canPop(context) ? kToolbarHeight : 0) -
        48 -
        32;
    final twoLines =
        largerText(context) &&
        lineWidth(
              context,
              tr.gameDiyTitle,
              Theme.of(context).appBarTheme.titleTextStyle ??
                  const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ) >
            titleRoom;
    return Focus(
      autofocus: true,
      onKeyEvent: (_, e) => _keys.handle(e),
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: twoLines ? 80 : null,
          title: Text(tr.gameDiyTitle, softWrap: twoLines, maxLines: 2),
          actions: [const SettingsButton()],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    pageMargin,
                    pageTopGap,
                    pageMargin,
                    16,
                  ),
                  children: [
                    _languageBox(lang),
                    const SizedBox(height: 12),
                    _pair(
                      SwipeChoice<DiyBoard>(
                        title: tr.gameBoard,
                        items: [for (final b in DiyBoard.values) (b, b.label)],
                        selected: _board,
                        onChanged: _pickBoard,
                        filled: true,
                      ),
                      SwipeChoice<bool>(
                        title: tr.gameRules,
                        items: [
                          (true, tr.gameLockdown),
                          (false, tr.gameClassic),
                        ],
                        selected: _lockdown,
                        onChanged: _pickRules,
                        filled: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _pair(
                      SwipeChoice<int?>(
                        title: tr.gameTimer,
                        items: [
                          (60, tr.gameOneMinute),
                          (300, tr.gameFiveMinutes),
                          (null, tr.gameUnlimited),
                        ],
                        selected: _seconds,
                        onChanged: (s) => setState(() => _seconds = s),
                        filled: true,
                      ),
                      SwipeChoice<bool>(
                        title: tr.gameSource,
                        items: [
                          (false, tr.gameClassic),
                          (true, tr.gameGeography),
                        ],
                        selected: _geography,
                        onChanged: _pickSource,
                        filled: true,
                      ),
                    ),
                    const SizedBox(height: 14),
                    DotSlider<int>(
                      title: tr.gameLength,
                      items: [for (final n in _lengths) (n, '$n', '')],
                      selected: _length,
                      onChanged: _pickLength,
                    ),
                    const SizedBox(height: 12),
                    DotSlider<int>(
                      title: tr.gameTries,
                      items: _triesItems,
                      selected: _triesItems.any((i) => i.$1 == _tries)
                          ? _tries
                          : _triesItems.first.$1,
                      onChanged: (t) => setState(() => _tries = t),
                    ),
                    const SizedBox(height: 12),
                    DotSlider<int>(
                      title: tr.gameHearts,
                      items: [
                        for (final (name, n) in lockdownHearts)
                          (n, '$n', _heartName(n, name)),
                      ],
                      selected: _hearts,
                      enabled: _mode == GameMode.lockdown,
                      onDisabledTap: () => _toast(tr.gameHeartsOnlyLockdown),
                      onChanged: (h) => setState(() => _hearts = h),
                    ),
                    const SizedBox(height: 18),
                    Caption(_yours),
                    const SizedBox(height: 8),
                    for (var b = 0; b < _words.length; b++) _tiles(c, b),
                    const SizedBox(height: 8),
                    Text(
                      problem ??
                          (_places
                              ? tr.gameNotePlace(_length)
                              : _board.boards > 1
                              ? tr.gameNoteFourWords(_length)
                              : tr.gameNoteOneWord(_length)),
                      key: const ValueKey('diy-note'),
                      style: TextStyle(
                        fontSize: captionSize,
                        color: problem == null ? dim : c.error,
                      ),
                    ),
                    const SizedBox(height: 18),
                    FilledButton(
                      key: const ValueKey('diy-make'),
                      onPressed: _ready ? _make : null,
                      child: Text(tr.gameCreateLink),
                    ),
                  ],
                ),
              ),
              LetterKeyboard(
                letters: _letters,
                onLetter: _type,
                onEnter: _make,
                onBack: _back,
                enterLabel: tr.gameCreate,
                enterEnabled: _ready,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Where the share menu is opened from; tests replace it.
Future<bool> Function(String) diyShare = shareText;

/// The made link: copied already, to copy again or to share.
class _LinkDialog extends StatefulWidget {
  const _LinkDialog({required this.link});
  final String link;

  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<_LinkDialog> {
  /// The line under the title: said here, not in a toast, which would sit
  /// under the dialog.
  /// What happened to the link, asked when shown so it follows the language.
  String Function() _said = () => tr.gameCopiedToClipboard;
  String get link => widget.link;

  Future<void> _copy() async {
    try {
      await Clipboard.setData(ClipboardData(text: link));
      if (mounted) setState(() => _said = () => tr.gameCopied);
    } catch (e) {
      appLog.w('diy', 'could not copy the link: ${e.runtimeType}');
    }
  }

  Future<void> _share() async {
    try {
      if (!await diyShare(link) && mounted) {
        setState(() => _said = () => tr.gameNoShareMenu);
      }
    } catch (e) {
      appLog.w('diy', 'could not share the link: ${e.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final dim = c.onSurface.withValues(alpha: dimAlpha);
    return HairlineDialog(
      title: tr.gameYourLink,
      closeKey: const ValueKey('diy-close'),
      closeTooltip: tr.gameClose,
      children: [
        Text(
          _said(),
          key: const ValueKey('diy-said'),
          style: TextStyle(fontSize: captionSize, color: dim),
        ),
        const SizedBox(height: 10),
        Container(
          key: const ValueKey('diy-link'),
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: c.surface,
            border: Border.fromBorderSide(hairline(c)),
            borderRadius: BorderRadius.circular(3),
          ),
          child: SelectableText(
            link,
            style: const TextStyle(fontSize: captionSize),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                key: const ValueKey('diy-copy'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: _copy,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(tr.gameCopy, maxLines: 1),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                key: const ValueKey('diy-share'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: _share,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(tr.gameShare, maxLines: 1),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Plays a made puzzle opened by a link, scored once, in its mode (not scored
/// where it was made); one already played on this phone opens as it ended, from the history (#284).
class DiyGate extends StatefulWidget {
  const DiyGate({super.key, required this.puzzle, this.sender});
  final DiyPuzzle puzzle;

  /// Who sent the link, when it names them.
  final LinkSender? sender;

  @override
  State<DiyGate> createState() => _DiyGateState();
}

class _DiyGateState extends State<DiyGate> {
  late final Future<WordBank?> _bank = _load();

  /// The page, settled once the words are known (see PuzzleGate).
  Widget? _page;

  Future<WordBank?> _load() async {
    final langs = await WordBank.languages();
    final found = langs.where((l) => l.code == widget.puzzle.lang);
    if (found.isEmpty) return null;
    final p = widget.puzzle;
    switch (p.mode) {
      case GameMode.equations:
        return (await Equations.load(found.first)).withWord(p.word);
      case GameMode.themed:
        final places = await Geography.load(found.first);
        return places.valid.contains(p.word) ? places : null;
      default:
        var bank = await WordBank.load(found.first);
        for (final w in p.words) {
          bank = bank.withWord(w);
        }
        return bank;
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<WordBank?>(
      future: _bank,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return Scaffold(
            appBar: AppBar(actions: [const SettingsButton()]),
            body: Center(child: Caption(tr.gameLoading)),
          );
        }
        final bank = snap.data;
        if (bank == null) return const HomePage();
        return _page ??= _pageOf(bank);
      },
    );
  }

  Widget _pageOf(WordBank bank) {
    final p = widget.puzzle;
    final length = p.word.length;
    keepSender(
      wordsGameKey(
        p.lang,
        p.mode,
        length: length,
        tries: p.tries,
        answers: p.words,
      ),
      widget.sender,
    );
    return linkGamePage(
      bank,
      mode: p.mode,
      length: length,
      tries: p.tries,
      answers: p.words,
      diy: p,
      limit: p.limit,
      play: (linkKey) => p.mode.multi
          ? MultiGamePage(
              bank: bank,
              practice: linkKey == null,
              linkKey: linkKey,
              daily: DailyMulti(
                '',
                p.mode,
                p.words,
                length: length,
                tries: p.tries,
              ),
              limit: p.limit,
              draw: p.draw,
              diy: p,
            )
          : GamePage(
              bank: bank,
              mode: p.mode,
              practice: linkKey == null,
              linkKey: linkKey,
              chosen: true,
              hearts: p.hearts,
              limit: p.limit,
              draw: p.draw,
              daily: Daily('', p.word, length: length, tries: p.tries),
              diy: p,
            ),
    );
  }
}
