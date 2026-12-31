import 'package:flutter/material.dart';

import 'achievements_page.dart' show achievementCount;
import 'app_log.dart';
import 'changelog.dart';
import 'daily.dart';
import 'daily_streak.dart';
import 'language_sheet.dart';
import 'language_switch.dart';
import 'logo.dart';
import 'style_chip.dart';
import 'today_page.dart' show openDaily;
import 'main.dart';
import 'mode_wheel.dart';
import 'modes.dart' show Draw, GameMode;
import 'page_column.dart';
import 'routes.dart';
import 'settings_button.dart' show openSettings;
import 'store.dart' show Achievement, achievements;
import 'ui.dart';
import 'update_check.dart' show appVersion;
import 'words.dart';
import 'l10n/tr.dart';

/// The height of the play button, the buttons beside it and the menu buttons.
const _buttonHeight = 52.0;

/// The narrowest window that counts as a desktop. Narrower is a phone, where the
/// play row sticks to the bottom of the screen; on a desktop it floats, as the
/// last row of the page.
const _desktopWidth = 600.0;

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<Language>? _langs;

  bool _howToShown = false;

  @override
  void initState() {
    super.initState();
    WordBank.languages().then((l) => setState(() => _langs = l));
    appState.addListener(_maybeShowChanges);
    appState.addListener(_maybeShowHowTo);
    _maybeShowChanges();
    _maybeShowHowTo();
  }

  @override
  void dispose() {
    appState.removeListener(_maybeShowChanges);
    appState.removeListener(_maybeShowHowTo);
    super.dispose();
  }

  bool _changesChecked = false;

  /// First start of a new version, for someone who has played before: lists
  /// what changed in it, once.
  Future<void> _maybeShowChanges() async {
    if (_changesChecked || !appState.loaded || !appState.canRemember) return;
    _changesChecked = true;
    final returning = appState.seenHowTo;
    if (appState.changelogSeen == appVersion) return;
    appState.noteChangelogSeen(appVersion);
    if (!returning || !showWhatsNew) return;
    final lines = await loadChangelog();
    if (lines.isEmpty || !mounted) return;
    showChangelog(context, lines);
  }

  /// First visit: open how to play once, and remember that it was shown.
  void _maybeShowHowTo() {
    if (_howToShown || !appState.loaded || appState.seenHowTo) return;
    if (!appState.canRemember) return;
    _howToShown = true;
    appState.markHowToSeen();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Navigator.pushNamed(
          context,
          Routes.howTo,
          arguments: onboardingArgument,
        );
      }
    });
  }

  /// The modes whose daily has not been finished today in [lang].
  Set<GameMode> _pendingDailies(String lang) {
    final today = dailyDate();
    return {
      for (final m in GameMode.loopFor(lang))
        if (m.hasDaily && !(appState.dailyFor(lang, today, m)?.over ?? false))
          m,
    };
  }

  /// The small second line under "daily": where today's daily word stands for
  /// [lang], or null before it is started.
  String? _dailyStatus(String lang) {
    final mode = appState.mode;
    final e = appState.dailyFor(lang, dailyDate(), mode);
    if (e == null) return null;
    if (!e.over) {
      return mode.limited
          ? '${e.guesses.length}/${dailyTriesOf(mode)}'
          : tr.gameGuessCount(e.guesses.length);
    }
    if (mode == GameMode.blitz && e.won!) {
      final n = appState.history.blitzSolvedOn(dailyDate(), lang);
      return n == null ? tr.gameSolved : tr.blitzSolvedCount(n);
    }
    return e.won! ? tr.gameSolvedIn(e.guesses.length) : tr.homeMissed;
  }

  /// "daily", with the status in a smaller font under it so a long status
  /// never wraps the button label onto three rows.
  Widget _dailyChild(String lang) {
    final status = _dailyStatus(lang);
    if (status == null) return Text(tr.homeDaily);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(tr.homeDaily),
        Text(
          status,
          style: const TextStyle(fontSize: captionSize, height: 1.1),
        ),
      ],
    );
  }

  Language _current(List<Language> langs) => langs.firstWhere(
    (l) => l.code == appState.lang,
    orElse: () => langs.first,
  );

  /// The language card: its flag and name, which opens the language
  /// sheet. Back (the phone's, or tapping outside) closes it and keeps the
  /// language.
  Widget _languageCard(
    BuildContext context,
    List<Language> langs,
    Language lang,
    int length,
  ) {
    final c = Theme.of(context).colorScheme;
    return InkWell(
      key: const ValueKey('language-button'),
      borderRadius: BorderRadius.circular(4),
      onTap: () async {
        final code = await showLanguageSheet(
          context,
          langs: langs,
          current: lang.code,
        );
        if (code == null || code == lang.code) return;
        final next = langs.firstWhere((l) => l.code == code);
        appState.setup(
          lang: code,
          length: next.lengths.contains(length) ? length : next.lengths.first,
        );
        followPuzzleLang(code);
      },
      child: Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: c.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          children: [
            FlagBadge(lang.flag),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                lang.name.toLowerCase(),
                key: const ValueKey('language-name'),
                style: const TextStyle(fontSize: 16),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(Icons.arrow_drop_down, color: c.onSurfaceVariant),
          ],
        ),
      ),
    );
  }

  /// How the answer is drawn, just above the play row: what it is in a few
  /// words, for the mode in view, and where it is among the choices (a dot for
  /// each). A tap goes on to the next; the longer sentence is a toast. Each mode
  /// keeps its own choice, and a daily is not affected by it.
  ///
  /// - the words of every mode but the next three: the curve, every word, or by
  ///   frequency;
  /// - the places: the curve, or every place;
  /// - the equations: every one is as likely as the next, so nothing to choose;
  /// - the mastermind: no word is drawn, the pool of a reply is random or the
  ///   largest.
  Widget _frequencyRow(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final mode = appState.mode;
    final (:label, :count, :at, :next) = _drawChoice(mode);
    void tap() {
      showToast(context, next());
    }

    return InkWell(
      key: const ValueKey('frequency-row'),
      borderRadius: BorderRadius.circular(4),
      onTap: tap,
      child: Padding(
        padding: const EdgeInsets.only(left: 4),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                key: const ValueKey('frequency-label'),
                style: TextStyle(
                  fontSize: 13,
                  color: count > 1
                      ? c.onSurfaceVariant
                      : c.onSurfaceVariant.withValues(alpha: dimAlpha),
                ),
              ),
            ),
            // where it is among the choices, as on the steppers
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Row(
                key: const ValueKey('frequency-dots'),
                children: [
                  for (var i = 0; i < count; i++)
                    Container(
                      width: 6,
                      height: 6,
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i == at ? c.primary : c.outlineVariant,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }

  /// What the draw row of [mode] says and does: its label, how many choices
  /// there are and which is in force, a function that goes on to the next (and
  /// returns the sentence for the toast).
  ({String label, int count, int at, String Function() next}) _drawChoice(
    GameMode mode,
  ) {
    String sentence(Draw d, GameMode m) => switch (d) {
      Draw.sigmoid =>
        m == GameMode.themed ? tr.homeSayPlaceSigmoid : tr.homeSayWordSigmoid,
      Draw.equal =>
        m == GameMode.themed ? tr.homeSayPlaceEqual : tr.homeSayWordEqual,
      Draw.frequency => tr.homeSayFrequency,
    };
    if (mode == GameMode.equations) {
      return (
        label: tr.homeEquationDraw,
        count: 1,
        at: 0,
        next: () => tr.homeSayEquations,
      );
    }
    if (mode == GameMode.mastermind) {
      final largest = appState.mastermindLargest;
      String go() {
        appState.setup(mastermindLargest: !largest);
        return !largest ? tr.homeSayLargest : tr.homeSayRandom;
      }

      return (
        label: largest ? tr.homePoolOfLargest : tr.homePoolOfRandom,
        count: 2,
        at: largest ? 1 : 0,
        next: go,
      );
    }
    final options = mode == GameMode.themed
        ? const [Draw.sigmoid, Draw.equal]
        : Draw.values;
    final draw = appState.draw;
    final at = options.indexOf(draw).clamp(0, options.length - 1);
    String go() {
      final d = options[(at + 1) % options.length];
      appState.setup(draw: d);
      return sentence(d, mode);
    }

    return (
      label: mode == GameMode.themed
          ? tr.homePlaceDrawOf(
              options[at] == Draw.equal
                  ? tr.homeDrawEveryPlace
                  : options[at].label,
            )
          : tr.homeWordDrawOf(options[at].label),
      count: options.length,
      at: at,
      next: go,
    );
  }

  /// The play row, the last row of the page: the mode button (its name, with
  /// chevrons, and a swipe over the whole area, turn the loop of modes; a tap
  /// opens the game modes), then play and the daily of that mode. Play shows no
  /// mode text: the button above it says which.
  Widget _playRow(BuildContext context, Language lang) {
    // a label that does not fit shrinks, so a long status never wraps
    Widget fit(Widget w) => FittedBox(fit: BoxFit.scaleDown, child: w);
    return ModeSwitch(
      mode: appState.mode,
      lang: appState.lang,
      height: _buttonHeight,
      onChanged: (m) => appState.setup(mode: m),
      pending: _pendingDailies(lang.code),
      onOpen: () => Navigator.pushNamed(context, Routes.gameModes),
      below: Row(
        children: [
          Expanded(
            child: FilledButton(
              key: const ValueKey('play-button'),
              style: FilledButton.styleFrom(
                fixedSize: const Size.fromHeight(_buttonHeight),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: EdgeInsets.zero,
              ),
              onPressed: () => Navigator.pushNamed(context, Routes.play),
              child: Text(tr.homePlay),
            ),
          ),
          if (appState.mode.hasDaily) ...[
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                key: const ValueKey('daily-button'),
                style: OutlinedButton.styleFrom(
                  fixedSize: const Size.fromHeight(_buttonHeight),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                // the daily goes by the server's time: asked again if it has
                // not been for a while, and opened once however often tapped
                onPressed: () => openDaily(context, null),
                child: fit(_dailyChild(lang.code)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// The most recently earned achievements, newest first, at most [n]: across
  /// the global ones and the current language's.
  List<Achievement> _recentAchievements([int n = 3]) {
    final ach = appState.ach;
    final earned = [
      for (final a in achievements)
        if ((ach[a.id]?.times ?? 0) > 0 && ach[a.id]!.latest != null) a,
    ]..sort((x, y) => ach[y.id]!.latest!.compareTo(ach[x.id]!.latest!));
    return earned.take(n).toList();
  }

  /// A full-width menu button, as tall as play. [trailing] sits on its right.
  Widget _menuButton(
    String label,
    String route, {
    Key? key,
    Widget? trailing,
  }) => SizedBox(
    width: double.infinity,
    height: _buttonHeight,
    child: OutlinedButton(
      key: key,
      onPressed: () => Navigator.pushNamed(context, route),
      child: trailing == null
          ? Text(label)
          : Row(
              children: [
                Expanded(child: Text(label)),
                trailing,
              ],
            ),
    ),
  );

  /// Opens my words. A failure is logged, not thrown.
  void _openWords(BuildContext context) {
    try {
      Navigator.pushNamed(context, Routes.words);
    } catch (e) {
      appLog.w('home', 'could not open my words: ${e.runtimeType}');
    }
  }

  /// The my words label, with the count of saved words when there are some.
  /// A failure to read the count is logged, and the label is plain.
  String _wordsLabel() {
    try {
      final n = appState.savedWords.length;
      return n > 0 ? tr.homeMyWordsCount(n) : tr.homeMyWords;
    } catch (e) {
      appLog.w('home', 'could not count my words: ${e.runtimeType}');
      return tr.homeMyWords;
    }
  }

  /// The glyphs of the latest achievements, newest first, or null for none.
  Widget? _recentGlyphs(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final recent = _recentAchievements();
    if (recent.isEmpty) return null;
    return Row(
      key: const ValueKey('recent-achievements'),
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final a in recent)
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: TablerIcon(
              a.icon,
              key: ValueKey('recent-ach-${a.id}'),
              size: 22,
              color: c.primary,
            ),
          ),
      ],
    );
  }

  /// The playstyle's glyph button and a history button beside it, a row like
  /// the achievements one.
  Widget _styleRow(BuildContext context) => Row(
    children: [
      StyleChip(
        size: _buttonHeight,
        onTap: () => Navigator.pushNamed(context, Routes.playstyle),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: SizedBox(
          height: _buttonHeight,
          child: OutlinedButton(
            key: const ValueKey('history-button'),
            onPressed: () => Navigator.pushNamed(context, Routes.history),
            child: Text(tr.homeHistory),
          ),
        ),
      ),
    ],
  );

  /// The frequency row above the play row.
  Widget _bottomBar(BuildContext context, Language lang) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _frequencyRow(context),
      const SizedBox(height: 4),
      _playRow(context, lang),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final langs = _langs;
    final c = Theme.of(context).colorScheme;
    // a phone sticks the play row to the bottom of the screen; a desktop lets it
    // float as the last row of the page
    return Scaffold(
      body: SafeArea(
        // (the width the page is given on a phone, the window's round the column)
        child: LayoutBuilder(
          builder: (context, outer) {
            final phone =
                outer.maxWidth < columnWidth ||
                PageColumn.windowWidthOf(context) < _desktopWidth;
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: langs == null
                    ? const SizedBox()
                    : ListenableBuilder(
                        listenable: appState,
                        builder: (context, _) {
                          final lang = _current(langs);
                          final length = lang.lengths.contains(appState.length)
                              ? appState.length
                              : lang.lengths.first;
                          final unlocked = appState.unlockedCount;
                          return Column(
                            children: [
                              Expanded(
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.fromLTRB(
                                    19,
                                    40,
                                    19,
                                    24,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        children: [
                                          const LexodleLogo(width: 56),
                                          const SizedBox(width: 16),
                                          // the name shrinks before it can crowd the
                                          // settings button
                                          Expanded(
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              alignment: Alignment.centerLeft,
                                              child: Text(
                                                'lexodle',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .displaySmall
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                              ),
                                            ),
                                          ),
                                          // settings, with about inside it
                                          IconButton(
                                            tooltip: tr.settingsTitle,
                                            constraints: const BoxConstraints(
                                              minWidth: 48,
                                              minHeight: 48,
                                            ),
                                            // the app's own icon set, like the
                                            // buttons below
                                            icon: Semantics(
                                              label: tr.settingsTitle,
                                              child: TablerIcon(
                                                'settings',
                                                size: 28,
                                                color: c.onSurface,
                                              ),
                                            ),
                                            onPressed: () =>
                                                openSettings(context),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Caption(tr.homeTagline),
                                      const SizedBox(height: 28),
                                      // the card says what it is (a flag and a
                                      // name), so it has no header
                                      _languageCard(
                                        context,
                                        langs,
                                        lang,
                                        length,
                                      ),
                                      const SizedBox(height: 20),
                                      const DailyStreak(),
                                      const SizedBox(height: 28),
                                      const Divider(),
                                      const SizedBox(height: 12),
                                      _menuButton(
                                        tr.homeAchievementsCount(
                                          unlocked,
                                          achievementCount(),
                                        ),
                                        Routes.achievements,
                                        key: const ValueKey(
                                          'achievements-button',
                                        ),
                                        trailing: _recentGlyphs(context),
                                      ),
                                      const SizedBox(height: 8),
                                      _styleRow(context),
                                      const SizedBox(height: 8),
                                      // how to play and my words side by side
                                      Row(
                                        children: [
                                          Expanded(
                                            child: SizedBox(
                                              height: _buttonHeight,
                                              child: OutlinedButton(
                                                key: const ValueKey(
                                                  'how-to-button',
                                                ),
                                                onPressed: () =>
                                                    Navigator.pushNamed(
                                                      context,
                                                      Routes.howTo,
                                                    ),
                                                child: Text(tr.helpHowToPlay),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: SizedBox(
                                              height: _buttonHeight,
                                              child: OutlinedButton(
                                                key: const ValueKey(
                                                  'words-button',
                                                ),
                                                onPressed: () =>
                                                    _openWords(context),
                                                child: Text(_wordsLabel()),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      // on a desktop the row floats: the last row
                                      if (!phone) ...[
                                        const SizedBox(height: 20),
                                        _bottomBar(context, lang),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                              // on a phone it sticks to the bottom
                              if (phone)
                                Padding(
                                  key: const ValueKey('pinned-play'),
                                  padding: const EdgeInsets.fromLTRB(
                                    19,
                                    8,
                                    19,
                                    16,
                                  ),
                                  child: _bottomBar(context, lang),
                                ),
                            ],
                          );
                        },
                      ),
              ),
            );
          },
        ),
      ),
    );
  }
}
