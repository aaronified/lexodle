import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:url_launcher/url_launcher.dart';

import 'about_facts.dart';
import 'app_log.dart';
import 'app_shell.dart';
import 'ladder.dart';
import 'learn_home.dart';
import 'logic.dart' show Mark, evaluate;
import 'logo.dart';
import 'main.dart' show appState;
import 'mode_wheel.dart' show modeIconName;
import 'modes.dart';
import 'routes.dart';
import 'tonal.dart';
import 'ui.dart';
import 'ui_kit.dart';
import 'update_check.dart' show appVersion;
import 'wiki_links.dart';
import 'words.dart';
import 'l10n/tr.dart';

/// Where the paper on the maths is (a draft).
final paperUri = Uri.parse(
  'https://github.com/aaronified/lexodle/tree/main/docs/paper',
);

/// What the app is and why it was made, above the licences on the about page:
/// its languages, what there is to learn in it, one guess with its maths, and
/// where to read more.
class AboutStory extends StatefulWidget {
  const AboutStory({super.key, this.open});

  /// How a link is opened (tests give their own).
  final Future<bool> Function(Uri uri)? open;

  @override
  State<AboutStory> createState() => _AboutStoryState();
}

class _AboutStoryState extends State<AboutStory> {
  List<Language> _languages = WordBank.loadedLanguages ?? const [];

  /// The mode picked in the learn card; until then the one learn shows.
  GameMode? _picked;

  @override
  void initState() {
    super.initState();
    if (_languages.isEmpty) _loadLanguages();
  }

  Future<void> _loadLanguages() async {
    try {
      final l = await WordBank.languages();
      if (mounted) setState(() => _languages = l);
    } catch (e) {
      appLog.w('about', 'could not read the languages: ${e.runtimeType}');
    }
  }

  Future<void> _visit(Uri uri) async {
    try {
      final ok = await (widget.open ?? (u) => launchUrl(u))(uri);
      if (!ok) appLog.w('about', 'a link was not opened');
    } catch (e) {
      appLog.w('about', 'could not open a link: ${e.runtimeType}');
    }
  }

  void _openLearn(GameMode mode) {
    try {
      if (openModes(appState.level).contains(mode)) {
        appState.setLearnMode(mode);
        appState.setLearnBarMode(mode);
      }
      if (!AppShell.showTab(context, 'learn')) {
        Navigator.of(context).pushNamed(Routes.learn);
      }
    } catch (e) {
      appLog.w('about', 'could not open learn: ${e.runtimeType}');
    }
  }

  String _number(num n) => NumberFormat.decimalPattern(tr.localeName).format(n);

  String _bits(double n) => NumberFormat.decimalPatternDigits(
    locale: tr.localeName,
    decimalDigits: 2,
  ).format(n);

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _hero(),
        _label(c, tr.homeAboutWhyLabel),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.fromLTRB(12, 2, 0, 2),
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: c.primary, width: 3)),
          ),
          child: Text(
            tr.homeAboutWhy,
            key: const ValueKey('about-why'),
            style: const TextStyle(
              fontSize: captionSize,
              height: 1.55,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (_languages.isNotEmpty) ...[
          _label(c, tr.homeAboutMeansLabel),
          _languagesCard(c),
        ],
        _label(c, tr.homeSectionLearn),
        ListenableBuilder(
          listenable: appState,
          builder: (context, _) => _learnCard(context),
        ),
        _label(c, tr.homeAboutMathsLabel),
        _mathsCard(context),
        _label(c, tr.homeAboutAppLabel),
        _appGroup(c),
      ],
    );
  }

  Widget _hero() => Padding(
    padding: const EdgeInsets.fromLTRB(pageMargin, 0, pageMargin, 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            LexodleLogo(width: 56),
            SizedBox(width: 14),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'lexodle',
                  style: TextStyle(
                    fontSize: 24,
                    height: 1,
                    letterSpacing: 1,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          tr.homeAboutTagline,
          key: const ValueKey('about-tagline'),
          style: const TextStyle(fontSize: 14, height: 1.45),
        ),
      ],
    ),
  );

  Widget _label(ColorScheme c, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(pageMargin, 20, pageMargin, 8),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: TextStyle(
          fontSize: captionSize,
          letterSpacing: 2,
          height: 1.4,
          color: c.onSurfaceVariant,
        ),
      ),
    ),
  );

  Widget _card(ColorScheme c, Key key, String title, List<Widget> children) =>
      Container(
        key: key,
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: tonesOf(context).s1,
          border: Border.all(color: c.outlineVariant),
          borderRadius: BorderRadius.circular(radiusContainer),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 17,
                height: 1.25,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            ...children,
          ],
        ),
      );

  TextStyle _small(ColorScheme c) =>
      TextStyle(fontSize: captionSize, height: 1.45, color: c.onSurfaceVariant);

  Widget _link(ColorScheme c, Key key, String text, VoidCallback onTap) =>
      Semantics(
        link: true,
        child: InkWell(
          key: key,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Align(
              alignment: Alignment.centerLeft,
              heightFactor: 1,
              child: Text(
                '$text ›',
                style: TextStyle(
                  fontSize: captionSize,
                  height: 1.45,
                  color: c.primary,
                  decoration: TextDecoration.underline,
                  decorationColor: c.primary.withValues(alpha: dimAlpha),
                ),
              ),
            ),
          ),
        ),
      );

  Widget _languagesCard(ColorScheme c) {
    final lengths = [for (final l in _languages) ...l.lengths];
    final count = _languages.length;
    return _card(
      c,
      const ValueKey('about-languages'),
      tr.homeAboutLanguages(count),
      [
        LayoutBuilder(
          builder: (context, box) {
            // six to a row
            final width = ((box.maxWidth - 5 * 6) / 6).floorToDouble();
            return Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final l in _languages)
                  Semantics(
                    label: l.name.toLowerCase(),
                    child: Container(
                      key: ValueKey('about-flag-${l.code}'),
                      width: width,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: tonesOf(context).s2,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: FlagBadge(l.flag),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 10),
        Text(
          tr.homeAboutWords(
            _number(aboutWordCount),
            lengths.reduce((a, b) => a < b ? a : b),
            lengths.reduce((a, b) => a > b ? a : b),
            count,
          ),
          key: const ValueKey('about-words'),
          style: _small(c),
        ),
      ],
    );
  }

  Widget _learnCard(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final modes = GameMode.loopFor(appState.lang);
    var mode = _picked ?? appState.learnMode;
    if (!modes.contains(mode)) mode = modes.first;
    final tabOpen = learnTabOpen(appState.level);
    final drillsOpen = appState.stepOpen('learn');
    final notes = [
      if (!tabOpen) tr.homeAboutTabAt(learnTabGames()),
      // a mode still to come is not on the learn tab yet: say when it is
      if (!isOpen(mode, appState.level))
        tr.homeAboutModeAt(mode.label, gamesToOpen(mode)),
      if (!drillsOpen) tr.homeAboutDrillsAt(gamesOf('learn')),
    ];
    return _card(c, const ValueKey('about-learn'), tr.homeAboutLessons, [
      ChoiceSlider<GameMode>(
        id: 'about-modes',
        compact: true,
        selected: mode,
        onChanged: (m) => setState(() => _picked = m),
        items: [
          for (final m in modes)
            ChoiceItem(value: m, label: m.label, icon: modeIconName(m)),
        ],
      ),
      const SizedBox(height: 10),
      _lessons(context, mode),
      if (notes.isNotEmpty) ...[
        const SizedBox(height: 10),
        Text(
          notes.join(' '),
          key: const ValueKey('about-learn-when'),
          style: _small(c),
        ),
      ],
      if (tabOpen)
        _link(
          c,
          const ValueKey('about-learn-link'),
          tr.homeAboutOpenLearn,
          () => _openLearn(mode),
        ),
    ]);
  }

  /// What the learn tab has for [mode], two to a row where they fit.
  Widget _lessons(BuildContext context, GameMode mode) {
    final c = Theme.of(context).colorScheme;
    final items = learnItemsOf(mode);
    final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
    return LayoutBuilder(
      builder: (context, box) {
        final columns = box.maxWidth >= 2 * 130 * scale + 6 ? 2 : 1;
        Widget chip(LearnItem item) => Container(
          key: ValueKey('about-lesson-${item.name}'),
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: tonesOf(context).s2,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              TablerIcon(item.icon(mode), size: 20, color: c.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  item.title(mode),
                  style: const TextStyle(fontSize: captionSize, height: 1.3),
                ),
              ),
            ],
          ),
        );
        return Column(
          children: [
            for (var i = 0; i < items.length; i += columns) ...[
              if (i > 0) const SizedBox(height: 6),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var j = i; j < i + columns; j++) ...[
                      if (j > i) const SizedBox(width: 6),
                      Expanded(
                        child: j < items.length
                            ? chip(items[j])
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _mathsCard(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final marks = evaluate(aboutAnswer, aboutGuess);
    final big = MediaQuery.textScalerOf(context).scale(10) > 12;
    final sub = _small(c);
    Widget pill(String name, String value, String which) => Expanded(
      child: Container(
        key: ValueKey('about-$which'),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
        decoration: BoxDecoration(
          color: tonesOf(context).s3,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 18,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                  color: metricColor(c, which),
                ),
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                name,
                style: TextStyle(
                  fontSize: captionSize,
                  color: c.onSurface.withValues(alpha: dimAlpha),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final pills = [
      pill(tr.sharedTextSkill, '$aboutSkill', 'skill'),
      pill(tr.sharedTextLuck, '+$aboutLuck', 'luck'),
      pill(tr.sharedTextRisk, '$aboutRisk', 'risk'),
      pill(tr.reviewBits, _bits(aboutBits), 'bits'),
    ];
    final columns = big ? 2 : 4;
    return _card(c, const ValueKey('about-maths'), tr.homeAboutGuessWorth, [
      Semantics(
        label: aboutGuess,
        excludeSemantics: true,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < aboutGuess.length; i++) ...[
                if (i > 0) const SizedBox(width: 5),
                _tile(c, aboutGuess[i], marks[i], i),
              ],
            ],
          ),
        ),
      ),
      const SizedBox(height: 8),
      for (final line in [
        tr.homeAboutExampleAnswer(aboutAnswer),
        tr.homeAboutExampleSetting,
        tr.homeAboutExampleFit(_number(aboutFitBefore), _number(aboutFitAfter)),
      ])
        Text(line, textAlign: TextAlign.center, style: sub),
      const SizedBox(height: 10),
      for (var i = 0; i < pills.length; i += columns) ...[
        if (i > 0) const SizedBox(height: 8),
        Row(
          children: [
            for (var j = i; j < i + columns; j++) ...[
              if (j > i) const SizedBox(width: 8),
              pills[j],
            ],
          ],
        ),
      ],
      const SizedBox(height: 10),
      Text(
        tr.homeAboutExpects(
          aboutGuess,
          _bits(aboutExpectedBits),
          aboutBestGuess,
          _bits(aboutBestBits),
        ),
        key: const ValueKey('about-expects'),
        style: sub,
      ),
      _link(
        c,
        const ValueKey('about-scores'),
        tr.homeAboutHowScores,
        () => _visit(WikiPage.skillLuckRisk.uri),
      ),
      _link(
        c,
        const ValueKey('about-paper'),
        tr.homeAboutPaper,
        () => _visit(paperUri),
      ),
      Text(tr.homeAboutPaperDraft, style: sub),
    ]);
  }

  /// A tile of the example, in the colours of the game's own.
  Widget _tile(ColorScheme c, String letter, Mark mark, int i) {
    final (fill, fg) = markColors(c, mark);
    return Container(
      key: ValueKey('about-tile-$i'),
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Padding(
            padding: EdgeInsets.only(bottom: TileMark.liftOf(c, mark, 46)),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                letter,
                style: TextStyle(
                  fontSize: 19,
                  height: 1,
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
            ),
          ),
          ?TileMark.onTile(c, mark, 46),
        ],
      ),
    );
  }

  Widget _appGroup(ColorScheme c) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: FlatGroups(
      child: GroupedList(
        rows: [
          GroupRow(
            key: const ValueKey('about-version'),
            title: Text(tr.homeAboutVersion),
            trailing: const Text(appVersion),
            chevron: false,
          ),
          GroupRow(
            key: const ValueKey('about-wiki'),
            title: Text(tr.homeAboutWiki),
            onTap: () => _visit(Uri.parse(wikiBase)),
          ),
        ],
      ),
    ),
  );
}
