import 'package:flutter/material.dart';

import '../app_log.dart';
import '../daily.dart' show mastermindDailyTries;
import '../l10n/tr.dart';
import '../main.dart' show appState;
import '../mode_wheel.dart';
import '../modes.dart';
import '../motion.dart';
import '../tonal.dart' show tonesOf;
import '../ui.dart';

/// The idea of each mode in a line, and the rule that differs in a line. Checked
/// against the how-to text of each mode (`modeHelp` in help.dart) and the
/// ladder notes (ladder.dart).
String _idea(GameMode m) => switch (m) {
  GameMode.quartet => tr.firstrunIdeaQuartet,
  GameMode.relay => tr.firstrunIdeaRelay,
  GameMode.lockdown => tr.firstrunIdeaLockdown,
  GameMode.themed => tr.firstrunIdeaThemed,
  GameMode.blind => tr.firstrunIdeaBlind,
  GameMode.equations => tr.firstrunIdeaEquations,
  GameMode.mastermind => tr.firstrunIdeaMastermind,
  GameMode.classic => '',
};

String _rule(GameMode m) => switch (m) {
  GameMode.quartet => tr.firstrunRuleQuartet,
  GameMode.relay => tr.firstrunRuleRelay,
  GameMode.lockdown => tr.firstrunRuleLockdown,
  GameMode.themed => tr.firstrunRuleThemed,
  GameMode.blind => tr.firstrunRuleBlind,
  GameMode.equations => tr.firstrunRuleEquations,
  GameMode.mastermind => tr.firstrunRuleMastermind(mastermindDailyTries),
  GameMode.classic => '',
};

/// A swipeable card per mode (classic is left out: the player just played it).
/// The card sits at the top; "learn" and "next" ("finish" on the last page)
/// stay in one row at the bottom (issues #263, #290). [onLearn] gets the mode
/// shown, [onDone] ends the tour (the X or finish).
class ModesTourPage extends StatefulWidget {
  const ModesTourPage({super.key, required this.onLearn, required this.onDone});

  final void Function(GameMode mode) onLearn;
  final VoidCallback onDone;

  @override
  State<ModesTourPage> createState() => _ModesTourPageState();
}

class _ModesTourPageState extends State<ModesTourPage> {
  final _modes = [
    for (final m in GameMode.loopFor(appState.lang))
      if (m != GameMode.classic) m,
  ];

  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _learn() {
    try {
      widget.onLearn(_modes[_page]);
    } catch (e) {
      appLog.w('modes_tour.learn', '${e.runtimeType}');
    }
  }

  void _next() {
    final i = (_page + 1).clamp(0, _modes.length - 1);
    try {
      if (Motion.off(context)) {
        _controller.jumpToPage(i);
      } else {
        _controller.animateToPage(
          i,
          duration: Motion.sheet,
          curve: Motion.enter,
        );
      }
    } catch (e) {
      appLog.w('modes_tour.next', '${e.runtimeType}');
      setState(() => _page = i);
    }
  }

  void _done() {
    try {
      widget.onDone();
    } catch (e) {
      appLog.w('modes_tour.done', '${e.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final last = _page == _modes.length - 1;
    final top = MediaQuery.sizeOf(context).height < 700 ? 40.0 : 64.0;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: [
              SizedBox(
                height: 48,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        tr.firstrunTourTitle,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('tour-close'),
                      tooltip: tr.firstrunTourClose,
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      onPressed: _done,
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: PageView.builder(
                  key: const ValueKey('tour-pages'),
                  controller: _controller,
                  itemCount: _modes.length,
                  onPageChanged: (i) => setState(() => _page = i),
                  itemBuilder: (_, i) => _card(c, _modes[i], top),
                ),
              ),
              _dots(context, c),
              const SizedBox(height: 16),
              SizedBox(
                height: 48,
                child: LayoutBuilder(
                  builder: (context, box) => Row(
                    key: const ValueKey('tour-nav'),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // a third of the row, more when its word needs it
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          minWidth: (box.maxWidth - 8) / 3,
                          maxWidth: box.maxWidth / 2,
                        ),
                        child: FilledButton.tonal(
                          key: const ValueKey('tour-learn'),
                          onPressed: _learn,
                          child: Text(tr.firstrunTourLearn),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: last
                            ? FilledButton(
                                key: const ValueKey('tour-finish'),
                                onPressed: _done,
                                child: Text(tr.firstrunTourFinish),
                              )
                            : FilledButton(
                                key: const ValueKey('tour-next'),
                                onPressed: _next,
                                child: Text(tr.firstrunTourNext),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  /// The pager: a grey dot per mode, the current one a pink bar.
  Widget _dots(BuildContext context, ColorScheme c) {
    final faint = tonesOf(context).faint;
    final time = Motion.off(context) ? Duration.zero : Motion.scroll;
    return SizedBox(
      height: 12,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < _modes.length; i++)
            AnimatedContainer(
              key: ValueKey('tour-dot-$i'),
              duration: time,
              width: i == _page ? 24 : 8,
              height: 8,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                color: i == _page ? c.primary : faint,
              ),
            ),
        ],
      ),
    );
  }

  Widget _card(ColorScheme c, GameMode m, double top) => SingleChildScrollView(
    padding: EdgeInsets.only(top: top, bottom: 16),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(child: TablerIcon(modeIconName(m), size: 72, color: c.primary)),
        const SizedBox(height: 14),
        Text(
          m.label,
          key: ValueKey('tour-name-${m.name}'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 14),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Column(
              children: [
                Text(
                  _idea(m),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 14, height: 1.6),
                ),
                const SizedBox(height: 10),
                Text(
                  _rule(m),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.6,
                    color: c.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
