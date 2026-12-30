import 'package:flutter/material.dart';

import 'motion.dart';

import 'app_log.dart';
import 'blind_solver.dart';
import 'diy.dart' show diyLengths;
import 'equation_solver.dart';
import 'equations.dart' show equationLengths;
import 'geography.dart';
import 'l10n/tr.dart';
import 'ladder.dart';
import 'language_sheet.dart';
import 'main.dart';
import 'mode_filter.dart';
import 'modes.dart';
import 'multi_solver.dart';
import 'routes.dart';
import 'settings_button.dart';
import 'solver.dart';
import 'solver_gate.dart';
import 'stepper_choice.dart';
import 'ui.dart';
import 'ui_kit.dart';
import 'words.dart';

/// The page behind the solver: the solver of the mode chosen. The mode, the
/// language and the length are chosen in the solver settings sheet, and change
/// only this page, never the mode in view or the saved settings. Every solver
/// works on the full list, and stops at a guess of a game in progress (see
/// [SolverGate]).
///
/// It opens on [mode] when given (the learn tab passes the mode it shows), and
/// otherwise on the free play mode, never on a mode only browsed in learn
/// (#331).
class SolverHubPage extends StatefulWidget {
  const SolverHubPage({super.key, this.mode});

  /// The mode to open on, or null for the free play mode.
  final GameMode? mode;

  @override
  State<SolverHubPage> createState() => _SolverHubPageState();
}

class _SolverHubPageState extends State<SolverHubPage> {
  late GameMode _mode = _first();

  // The solver's own settings: null until chosen, then the default is used.
  String? _lang;
  int? _length;
  List<Language> _langs = WordBank.loadedLanguages ?? const [];

  @override
  void initState() {
    super.initState();
    if (_langs.isEmpty) {
      WordBank.languages()
          .then((l) {
            if (mounted) setState(() => _langs = l);
          })
          .catchError((Object e) {
            appLog.w(
              'solver',
              'could not list the languages: ${e.runtimeType}',
            );
          });
    }
  }

  List<GameMode> get _modes => [
    for (final m in openModes(appState.level))
      if (!m.added && GameMode.loopFor(appState.lang).contains(m)) m,
  ];

  GameMode _first() {
    final m = widget.mode ?? appState.mode;
    return _modes.contains(m) ? m : GameMode.classic;
  }

  bool get _fixedLanguage =>
      _mode == GameMode.themed || _mode == GameMode.equations;

  String get _language => _fixedLanguage ? 'en' : (_lang ?? appState.lang);

  Language? get _languageInfo {
    for (final l in _langs) {
      if (l.code == _language) return l;
    }
    return null;
  }

  /// The lengths the slider offers for the mode.
  List<int> get _lengths {
    switch (_mode) {
      case GameMode.themed:
        return Geography.counts.keys.toList()..sort();
      case GameMode.equations:
        return equationLengths;
      default:
        final l = _languageInfo;
        final have = [
          for (final n in diyLengths)
            if (l == null || l.lengths.contains(n)) n,
        ];
        return have.isEmpty ? diyLengths : have;
    }
  }

  int get _defaultLength =>
      _mode == GameMode.equations ? appState.eqLength : appState.length;

  int get _lengthNow {
    final l = _lengths;
    final n = _length;
    if (n != null && l.contains(n)) return n;
    if (l.contains(_defaultLength)) return _defaultLength;
    return l.isEmpty ? _defaultLength : l.first;
  }

  int get _defaultTries => switch (_mode) {
    GameMode.lockdown => lockdownTries,
    GameMode.mastermind => 99,
    GameMode.blind => appState.blindTries,
    GameMode.equations => appState.eqTries,
    GameMode.quartet || GameMode.relay => triesFor(_mode, appState.tries),
    _ => appState.tries,
  };

  /// The tries the game of the mode starts with: the solver does not change
  /// them (they only shape its advice near the end).
  int get _triesNow => _defaultTries;

  Future<void> _openOptions() async {
    try {
      // a sheet like every other: the page colour, the title and the close
      await showModalBottomSheet<void>(
        context: context,
        sheetAnimationStyle: sheetMotion(context),
        isScrollControlled: true,
        useSafeArea: true,
        builder: (sheet) => StatefulBuilder(
          builder: (sheet, setSheet) => _options(sheet, () {
            setState(() {});
            setSheet(() {});
          }),
        ),
      );
    } catch (e) {
      appLog.w('solver', 'could not open the settings: ${e.runtimeType}');
    }
  }

  Future<void> _pickLanguage(BuildContext sheet, VoidCallback refresh) async {
    try {
      final code = await showLanguageSheet(
        sheet,
        langs: _langs,
        current: _language,
      );
      if (!mounted || code == null || code == _language) return;
      _lang = code;
      // the lengths of the new language may not include the one chosen
      refresh();
    } catch (e) {
      appLog.w('solver', 'could not pick the language: ${e.runtimeType}');
    }
  }

  /// The languages of the language stepper: every one known, by its own name;
  /// the code alone until they are listed.
  List<(String, String, String?)> get _languageChoices {
    final out = <(String, String, String?)>[
      for (final l in _langs) (l.code, l.name.toLowerCase(), null),
    ];
    if (!out.any((l) => l.$1 == _language)) {
      out.insert(0, (_language, _language, null));
    }
    return out;
  }

  Widget? _flagOf(String code) {
    for (final l in _langs) {
      if (l.code == code) return FlagBadge(l.flag, size: 16);
    }
    return null;
  }

  Widget _options(BuildContext sheet, VoidCallback refresh) {
    final c = Theme.of(sheet).colorScheme;
    final dim = c.onSurface.withValues(alpha: dimAlpha);
    return SheetFrame(
      title: tr.reviewSolverSettings,
      closeKey: const ValueKey('solver-options-close'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ModeFilter(
            showAll: false,
            modes: _modes,
            selected: _mode,
            onSelect: (m) {
              if (m == null) return;
              _mode = m;
              refresh();
            },
          ),
          const SizedBox(height: 14),
          // geography and equations are in english only: greyed out, as the
          // helper is in the mode settings
          KeyedSubtree(
            key: const ValueKey('solver-language-fade'),
            child: AbsorbPointer(
              absorbing: _fixedLanguage,
              child: ExcludeFocus(
                excluding: _fixedLanguage,
                child: StepperChoice<String>(
                  key: const ValueKey('solver-language'),
                  compact: true,
                  off: _fixedLanguage,
                  caption: tr.reviewLanguage,
                  semanticLabel: tr.reviewLanguage,
                  items: _languageChoices,
                  selected: _language,
                  leading: _flagOf,
                  onTap: () {
                    if (_fixedLanguage || _langs.isEmpty) return;
                    _pickLanguage(sheet, refresh);
                  },
                  onChanged: (code) {
                    if (_fixedLanguage) return;
                    _lang = code;
                    refresh();
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          // a number, so the dot slider, shortest to longest
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: DotSlider<int>(
              key: const ValueKey('solver-length'),
              title: tr.reviewLength,
              // the lengths may still be loading: the one in use alone till then
              items: [
                for (final n in _lengths.isEmpty ? [_lengthNow] : _lengths)
                  (n, '$n', ''),
              ],
              selected: _lengthNow,
              onChanged: (n) {
                _length = n;
                refresh();
              },
            ),
          ),
          const SizedBox(height: 14),
          Text(
            tr.reviewSolverStops,
            style: TextStyle(fontSize: captionSize, color: dim),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _mode == GameMode.classic
              ? tr.reviewSolver
              : tr.reviewSolverMode(_mode.label),
          key: const ValueKey('solver-title'),
        ),
        actions: [
          IconButton(
            key: const ValueKey('solver-options'),
            tooltip: tr.reviewSolverSettings,
            icon: TablerIcon(
              'adjustments-horizontal',
              size: 24,
              color: c.onSurface,
            ),
            onPressed: _openOptions,
          ),
          const SettingsButton(),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(children: [Expanded(child: _solver(_mode))]),
          ),
        ),
      ),
    );
  }

  /// The solver of [m], keyed by the mode, language, length and tries so that
  /// a change of any rebuilds it (and its guesses are lost).
  Widget _solver(GameMode m) {
    final lang = _language;
    final n = _lengthNow;
    final t = _triesNow;
    final key = ValueKey('${m.name}-$lang-$n-$t');
    switch (m) {
      case GameMode.equations:
        return BankGate(
          bare: true,
          key: key,
          equations: true,
          lang: lang,
          builder: (bank) => EquationSolverPage(
            bank: bank,
            length: n,
            tries: t,
            inPlay: SolverGate.inPlay(),
          ),
        );
      case GameMode.themed:
        return BankGate(
          bare: true,
          key: key,
          places: true,
          lang: lang,
          builder: (bank) => SolverPage(
            key: ValueKey('places-$n'),
            bank: bank,
            mode: GameMode.themed,
            length: n,
            tries: t,
            inPlay: SolverGate.inPlay(),
          ),
        );
      default:
        return BankGate(
          bare: true,
          key: key,
          lang: lang,
          builder: (bank) => _words(m, bank, n, t),
        );
    }
  }

  Widget _words(GameMode m, WordBank bank, int n, int t) {
    final inPlay = SolverGate.inPlay();
    switch (m) {
      case GameMode.quartet:
      case GameMode.relay:
        return MultiSolverPage(
          bank: bank,
          mode: m,
          length: n,
          tries: t,
          inPlay: inPlay,
        );
      case GameMode.blind:
        return BlindSolverPage(bank: bank, length: n, tries: t, inPlay: inPlay);
      case GameMode.mastermind:
        // unlimited tries, so a large number
        return SolverPage(
          bank: bank,
          mode: m,
          length: n,
          tries: 99,
          inPlay: inPlay,
        );
      default:
        return SolverPage(
          bank: bank,
          mode: m,
          length: n,
          tries: t,
          inPlay: inPlay,
        );
    }
  }
}
