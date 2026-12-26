import 'package:flutter/material.dart';

import '../app_log.dart';
import '../l10n/tr.dart';
import '../main.dart' show appState;
import '../store.dart' show ThemeChoice;
import '../ui.dart';
import '../ui_kit.dart' show OneLine;
import '../words.dart';

/// The first screen of the first run: the language, the theme (light, dark,
/// black and system, as the settings have them), then start playing. A
/// veteran skips the first game with the text button.
class LanguageThemePage extends StatefulWidget {
  const LanguageThemePage({
    super.key,
    required this.onStart,
    required this.onSkip,
    this.languages,
  });

  final VoidCallback onStart;
  final VoidCallback onSkip;

  /// The languages to list; the word lists' own by default.
  final Future<List<Language>>? languages;

  @override
  State<LanguageThemePage> createState() => _LanguageThemePageState();
}

class _LanguageThemePageState extends State<LanguageThemePage> {
  List<Language> _all = const [];
  bool _more = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final ls = await (widget.languages ?? WordBank.languages());
      if (mounted) setState(() => _all = ls);
    } catch (e) {
      appLog.w('first-run', 'languages not loaded ${e.runtimeType}');
    }
  }

  void _setLang(String code) {
    try {
      appState.setup(lang: code);
      // a pick closes the list: the chosen language is on top
      if (mounted) setState(() => _more = false);
    } catch (e) {
      appLog.w('first-run', 'language not set ${e.runtimeType}');
    }
  }

  void _setTheme(ThemeChoice t) {
    try {
      appState.setThemeChoice(t);
    } catch (e) {
      appLog.w('first-run', 'theme not set ${e.runtimeType}');
    }
  }

  /// One language: tap to choose it. The chosen one is tinted.
  Widget _langRow(ColorScheme c, Language l) {
    final on = appState.lang == l.code;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: on ? c.secondaryContainer : c.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          key: ValueKey('lang-${l.code}'),
          borderRadius: BorderRadius.circular(6),
          onTap: () => _setLang(l.code),
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                FlagBadge(l.flag, size: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l.name.toLowerCase(),
                    style: TextStyle(
                      color: on ? c.onSecondaryContainer : c.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The row the other languages fold under: a tap opens or closes them.
  Widget _fold(ColorScheme c, int n) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      type: MaterialType.transparency,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: hairline(c),
      ),
      child: InkWell(
        key: const ValueKey('more-languages'),
        borderRadius: BorderRadius.circular(6),
        onTap: () => setState(() => _more = !_more),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _more
                      ? tr.firstrunFewerLanguages
                      : tr.firstrunMoreLanguages(n),
                  style: TextStyle(
                    color: c.primary,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 1,
                  ),
                ),
              ),
              Icon(
                _more ? Icons.expand_less : Icons.expand_more,
                size: 22,
                color: c.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListenableBuilder(
              listenable: appState,
              builder: (context, _) {
                // the chosen language on top, the rest folded under one row
                final cur = _all.where((l) => l.code == appState.lang);
                final top = cur.isNotEmpty
                    ? cur.first
                    : (_all.isEmpty ? null : _all.first);
                final rest = [
                  for (final l in _all)
                    if (l != top) l,
                ];
                return Column(
                  children: [
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(
                          pageMargin,
                          24,
                          pageMargin,
                          12,
                        ),
                        children: [
                          const SizedBox(height: 8),
                          Center(
                            child: Text(
                              'lexodle',
                              style: Theme.of(context).textTheme.headlineMedium,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Center(
                            child: Text(
                              tr.firstrunTagline,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: c.onSurface.withValues(alpha: dimAlpha),
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          Caption(tr.firstrunWordLanguage),
                          const SizedBox(height: 8),
                          if (top != null) _langRow(c, top),
                          if (rest.isNotEmpty) _fold(c, rest.length),
                          if (_more)
                            for (final l in rest) _langRow(c, l),
                          const SizedBox(height: 12),
                          Material(
                            color: c.surfaceContainerHighest,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6),
                              side: hairline(c),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Caption(tr.firstrunTheme),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      for (final (t, label) in [
                                        (
                                          ThemeChoice.light,
                                          tr.firstrunThemeLight,
                                        ),
                                        (
                                          ThemeChoice.dark,
                                          tr.firstrunThemeDark,
                                        ),
                                        (
                                          ThemeChoice.black,
                                          tr.settingsThemeBlack,
                                        ),
                                        (
                                          ThemeChoice.system,
                                          tr.firstrunThemeSystem,
                                        ),
                                      ])
                                        Expanded(
                                          child: InkWell(
                                            key: ValueKey('theme-${t.name}'),
                                            onTap: () => _setTheme(t),
                                            child: Container(
                                              constraints: const BoxConstraints(
                                                minHeight: 44,
                                              ),
                                              alignment: Alignment.center,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 2,
                                                  ),
                                              color: appState.themeChoice == t
                                                  ? c.secondaryContainer
                                                  : c.surfaceContainerHigh,
                                              // shrinks, never wraps
                                              child: OneLine(
                                                label,
                                                alignment: Alignment.center,
                                                style: TextStyle(
                                                  fontWeight:
                                                      appState.themeChoice == t
                                                      ? FontWeight.bold
                                                      : null,
                                                  color:
                                                      appState.themeChoice == t
                                                      ? c.onSecondaryContainer
                                                      : c.onSurface,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                      ),
                    ),
                    // the two ways on stay in sight whatever is open
                    Container(
                      padding: const EdgeInsets.fromLTRB(
                        pageMargin,
                        12,
                        pageMargin,
                        4,
                      ),
                      decoration: BoxDecoration(
                        border: Border(top: hairline(c)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          FilledButton(
                            key: const ValueKey('start-playing'),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(48),
                            ),
                            onPressed: widget.onStart,
                            child: Text(
                              tr.firstrunStartPlaying,
                              textAlign: TextAlign.center,
                            ),
                          ),
                          const SizedBox(height: 4),
                          TextButton(
                            key: const ValueKey('i-know'),
                            style: TextButton.styleFrom(
                              minimumSize: const Size.fromHeight(44),
                            ),
                            onPressed: widget.onSkip,
                            child: Text(
                              tr.firstrunIKnow,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
