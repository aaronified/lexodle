import 'dart:async';

import 'package:flutter/material.dart';

import 'app_log.dart';
import 'custom_game_page.dart';
import 'custom_mode.dart';
import 'custom_words.dart';
import 'difficulty.dart';
import 'l10n/tr.dart';
import 'main.dart';
import 'modes.dart';
import 'motion.dart';
import 'packs.dart';
import 'page_sheet.dart';
import 'players.dart';
import 'players_ui.dart' show askSignIn, showNewVersusSheet;
import 'stepper_choice.dart';
import 'tonal.dart';
import 'ui.dart';
import 'ui_kit.dart';
import 'words.dart';

/// The icon of a pack.
String packIcon(WordPack p) => switch (p.id) {
  'geography' => 'world',
  'romance' => 'heart',
  'living' => 'butterfly',
  'food' => 'chef-hat',
  'anatomy' => 'lungs',
  'math' => 'calculator',
  'minerals' => 'diamond',
  'after_dark' => 'flame',
  _ => 'target',
};

/// Where the player puts custom modes together: three of them, each changed in
/// its place and kept as it is changed, to be played alone or in a duel.
class CustomModesPage extends StatefulWidget {
  const CustomModesPage({super.key, this.with_});

  /// The player a versus sent from here is to be with, when one was named.
  final PlayerFace? with_;

  @override
  State<CustomModesPage> createState() => _CustomModesPageState();
}

class _CustomModesPageState extends State<CustomModesPage> {
  static int _last = 0;
  int _slot = _last;
  CustomWords? _words;
  String? _loaded;
  bool _failed = false;

  /// The mode of the slot, with the packs that the language has.
  CustomMode get _mode {
    final m = appState.customMode(_slot);
    return m.copyWith(
      guesses: packsIn(appState.lang, m.guesses),
      targets: packsIn(appState.lang, m.targets),
    );
  }

  String get _saveKey => 'c|$_slot';

  void _set(CustomMode m) => appState.setCustomMode(_slot, m);

  /// Loads the words of the packs of the mode, when they are not those there.
  void _load() {
    final m = _mode;
    final key =
        '${appState.lang}|${m.guesses.join('.')}|${m.targets.join('.')}';
    if (key == _loaded) return;
    _loaded = key;
    unawaited(() async {
      try {
        final lang = (await WordBank.languages()).firstWhere(
          (l) => l.code == appState.lang,
        );
        final words = await CustomWords.load(lang, m);
        if (mounted && key == _loaded) {
          setState(() {
            _words = words;
            _failed = false;
          });
        }
      } catch (e) {
        appLog.w('custom', 'could not load the words: ${e.runtimeType}');
        if (mounted) setState(() => _failed = true);
      }
    }());
  }

  @override
  Widget build(BuildContext context) => PageSheet(
    title: tr.customTitle,
    child: ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        _load();
        final m = _mode;
        return Column(
          children: [
            Expanded(
              child: ListView(
                key: const ValueKey('custom-list'),
                padding: const EdgeInsets.fromLTRB(
                  pageMargin,
                  0,
                  pageMargin,
                  16,
                ),
                children: [
                  _slots(),
                  const SizedBox(height: 10),
                  _name(m),
                  const SizedBox(height: 12),
                  _difficulty(m),
                  const SizedBox(height: 12),
                  // (one pack is no choice)
                  if (WordPack.offered(appState.lang).length > 1) ...[
                    _packs(m),
                    const SizedBox(height: 8),
                  ],
                  _draw(m),
                  SectionLabel(tr.customRules),
                  _boards(m),
                  const SizedBox(height: 8),
                  _clock(m),
                  const SizedBox(height: 8),
                  _twists(m),
                ],
              ),
            ),
            _foot(m),
          ],
        );
      },
    ),
  );

  /// A [SegmentTrack] is made to lie on a card; here it is on the page.
  static Widget _track(BuildContext context, SegmentTrack track) =>
      DecoratedBox(
        decoration: BoxDecoration(
          color: tonesOf(context).s1,
          borderRadius: BorderRadius.circular(radiusContainer),
        ),
        child: Padding(padding: const EdgeInsets.all(3), child: track),
      );

  Widget _slots() => _track(
    context,
    SegmentTrack(
      items: [
        for (var i = 0; i < customSlots; i++)
          (
            '${i + 1}',
            i == _slot,
            () => setState(() => _last = _slot = i),
            ValueKey('custom-slot-$i'),
          ),
      ],
    ),
  );

  /// What it comes to: its rules are its name.
  Widget _name(CustomMode m) => Row(
    children: [
      TonalTile(m.icon),
      const SizedBox(width: 12),
      Expanded(
        child: Text(
          m.name,
          key: const ValueKey('custom-name'),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
    ],
  );

  List<int> get _lengths => _words?.bank.language.lengths ?? customLengths;

  Set<int> get _short => {
    if (_words case final w?)
      for (final n in _lengths)
        if (!enoughTargets(w.count(n))) n,
  };

  Widget _difficulty(CustomMode m) {
    final tries = CustomMode.triesOf(m.rules);
    return DifficultyMatrix(
      key: const ValueKey('custom-matrix'),
      compact: true,
      tries: m.tries,
      levels: m.unlimited
          ? const [('endless', 0)]
          : m.has(CustomRule.blitz)
          ? [('normal', m.tries)]
          : [for (final (i, l) in triesLevels.indexed) (l.$1, tries[i])],
      length: m.length,
      lengths: _lengths,
      blocked: _short,
      available: _words?.count(m.length),
      onChanged: (t, n) => _set(
        m.copyWith(
          length: n,
          level: m.unlimited || m.has(CustomRule.blitz)
              ? null
              : tries.indexOf(t),
        ),
      ),
    );
  }

  // --- the words ---

  String _named(Iterable<String> ids) => [
    for (final p in WordPack.offered(appState.lang))
      if (ids.contains(p.id)) p.label,
  ].join(', ');

  Widget _packs(CustomMode m) => GroupedList(
    rows: [
      GroupRow(
        key: const ValueKey('custom-guesses'),
        leading: const TonalTile('list'),
        title: Text(tr.customGuesses),
        subtitle: Text(_named({...m.guesses, ...m.targets})),
        onTap: () => _pickPacks(targets: false),
      ),
      GroupRow(
        key: const ValueKey('custom-targets'),
        leading: const TonalTile('target'),
        title: Text(tr.customTargets),
        subtitle: Text(_named(m.targets)),
        onTap: () => _pickPacks(targets: true),
      ),
    ],
  );

  Future<void> _pickPacks({required bool targets}) => showAppSheet<void>(
    context,
    builder: (_) => ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final m = _mode;
        final on = targets ? m.targets : m.guesses;
        final packs = WordPack.offered(appState.lang);
        return SheetFrame(
          title: targets ? tr.customTargets : tr.customGuesses,
          note: targets ? null : tr.customGuessesNote,
          child: GroupedList(
            rows: [
              for (final p in packs)
                () {
                  // (an answer can always be guessed)
                  final fixed = !targets && m.targets.contains(p.id);
                  final ticked = on.contains(p.id) || fixed;
                  final can = !fixed && !(ticked && on.length == 1);
                  return GroupRow(
                    key: ValueKey('pack-${p.id}'),
                    leading: TonalTile(packIcon(p)),
                    title: Text(p.label),
                    trailing: _dimmed(!can, TickBox(ticked)),
                    chevron: false,
                    onTap: !can
                        ? null
                        : () {
                            final now = [
                              for (final q in packs)
                                if (q.id == p.id ? !ticked : on.contains(q.id))
                                  q.id,
                            ];
                            _set(
                              targets
                                  ? m.copyWith(targets: now)
                                  : m.copyWith(guesses: now),
                            );
                          },
                  );
                }(),
            ],
          ),
        );
      },
    ),
  );

  static Widget _dimmed(bool dim, Widget child) =>
      dim ? Opacity(opacity: .45, child: child) : child;

  Widget _draw(CustomMode m) => StepperChoice<Draw>(
    key: const ValueKey('custom-draw'),
    compact: true,
    caption: tr.homeWordDraw,
    semanticLabel: tr.homeWordDraw,
    items: [
      (Draw.sigmoid, Draw.sigmoid.label, tr.homeDrawSigmoidShort),
      (Draw.equal, Draw.equal.label, tr.homeDrawEqualShort),
      (Draw.frequency, Draw.frequency.label, tr.homeDrawFrequencyShort),
    ],
    selected: m.draw,
    onChanged: (d) => _set(m.copyWith(draw: d)),
  );

  // --- the rules ---

  /// One of [rules] or none of them ([none]), side by side; one that clashes is
  /// faint, with the reason under it all.
  Widget _choice(CustomMode m, String none, List<CustomRule> rules) {
    final off = {
      for (final (i, r) in rules.indexed)
        if (m.clash(r) != null) i + 1,
    };
    // (each reason once, with the rules it holds for)
    final why = <CustomClash, List<CustomRule>>{};
    for (final r in rules) {
      if (m.clash(r) case final c?) (why[c] ??= []).add(r);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _track(
          context,
          SegmentTrack(
            wrap: true,
            dimmed: off,
            items: [
              (
                none,
                !rules.any(m.has),
                () {
                  final on = rules.where(m.has).firstOrNull;
                  if (on != null) _set(m.turn(on, false));
                },
                ValueKey('custom-no-${rules.first.name}'),
              ),
              for (final r in rules)
                (
                  r.label,
                  m.has(r),
                  () => m.clash(r) == null ? _set(m.turn(r, true)) : null,
                  ValueKey('custom-${r.name}'),
                ),
            ],
          ),
        ),
        for (final MapEntry(:key, :value) in why.entries)
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 4, 2, 0),
            child: Caption(
              '${[for (final r in value) r.label].join(', ')}: ${key.why}',
            ),
          ),
      ],
    );
  }

  Widget _boards(CustomMode m) =>
      _choice(m, tr.customOneWord, CustomRule.boards);

  Widget _clock(CustomMode m) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _choice(m, tr.customNoClock, CustomRule.clocks),
      if (m.has(CustomRule.limit))
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 8, 2, 0),
          child: DotSlider<int>(
            key: const ValueKey('custom-seconds'),
            id: 'custom seconds',
            title: tr.customLimit,
            items: [
              for (final s in customLimits) (s, tr.customMinutes(s ~/ 60), ''),
            ],
            selected: m.seconds,
            onChanged: (s) => _set(m.copyWith(seconds: s)),
          ),
        )
      else if (m.run)
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 4, 2, 0),
          child: Caption(CustomRule.clocks.firstWhere(m.has).sub),
        ),
    ],
  );

  Widget _twists(CustomMode m) => GroupedList(
    rows: [
      for (final r in CustomRule.twists)
        () {
          final why = m.clash(r);
          return GroupRow(
            key: ValueKey('custom-${r.name}'),
            leading: _dimmed(why != null, TonalTile(r.icon)),
            title: _dimmed(why != null, Text(r.label)),
            subtitle: Text(why?.why ?? r.sub),
            trailing: _dimmed(why != null, TickBox(m.has(r))),
            chevron: false,
            onTap: why != null ? null : () => _set(m.turn(r, !m.has(r))),
            below: r == CustomRule.lockdown && m.has(r)
                ? Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: DotSlider<int>(
                      key: const ValueKey('custom-hearts'),
                      id: 'custom hearts',
                      title: tr.gameHearts,
                      items: [
                        for (final n in const [1, 2, 3, 4, 5, 6, 7])
                          (n, '$n', ''),
                      ],
                      selected: m.hearts,
                      onChanged: (n) => _set(m.copyWith(hearts: n)),
                    ),
                  )
                : null,
          );
        }(),
    ],
  );

  // --- playing it ---

  /// The game that was left in this slot, when it is still of this mode.
  bool get _going {
    final kept = appState.progressFor(_saveKey);
    return kept != null &&
        kept['l'] == appState.lang &&
        kept['c'] == _mode.code;
  }

  Widget _foot(CustomMode m) {
    final words = _words;
    final count = words?.count(m.length);
    final short = count != null && !enoughTargets(count);
    final can = words != null && !short;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(pageMargin, 8, pageMargin, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (short || _failed)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _failed ? tr.homeCouldNotLoadWords : tooFewAnswers(count),
                  key: const ValueKey('custom-why'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const ValueKey('custom-duel'),
                    // (the server cannot be told yet that it is for adults)
                    onPressed: can && !words.bank.adult
                        ? () => _duel(m, words)
                        : null,
                    child: OneLine(
                      tr.playersVersus,
                      alignment: Alignment.center,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    key: const ValueKey('custom-play'),
                    onPressed: can ? () => _play(m, words) : null,
                    child: OneLine(
                      _going ? tr.homeContinue : tr.homePlay,
                      alignment: Alignment.center,
                    ),
                  ),
                ),
              ],
            ),
            if (can && _going)
              TextButton(
                key: const ValueKey('custom-restart'),
                onPressed: () {
                  appState.clearProgress(_saveKey);
                  _play(m, words);
                },
                child: Text(tr.customNewGame),
              ),
          ],
        ),
      ),
    );
  }

  void _play(CustomMode m, CustomWords words) {
    unawaited(
      Navigator.push(
        context,
        AppPageRoute<void>(
          builder: (_) => CustomGamePage(words: words, mode: m, slot: _slot),
        ),
      ).then((_) {
        // (the game that is left there, or none)
        if (mounted) setState(() {});
      }),
    );
  }

  Future<void> _duel(CustomMode m, CustomWords words) async {
    if (!await askSignIn(context) || !mounted) return;
    await showNewVersusSheet(
      context,
      with_: widget.with_,
      custom: m,
      words: words,
    );
  }
}
