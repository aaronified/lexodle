import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';

import 'app_log.dart';
import 'auto_backup.dart';
import 'backup.dart';
import 'changelog.dart';
import 'donate.dart';
import 'haptics.dart';
import 'l10n/tr.dart';
import 'sounds.dart';
import 'log_section.dart';
import 'logic.dart' show Mark;
import 'precomputed_local.dart';
import 'precomputed_section.dart';
import 'reminders.dart' show Reminders;
import 'main.dart';
import 'page_sheet.dart';
import 'routes.dart';
import 'update_section.dart';
import 'tonal.dart';
import 'ui.dart';
import 'ui_kit.dart';
import 'wiki_links.dart';

/// The settings page: look, play, reminders, backup, updates, log, support,
/// what's new, and the way to about and licences. Each section has its caption,
/// its controls and at most one short line, and opens with its step of the
/// ladder. Changes apply and are saved as they are made. It is a route of its
/// own ([Routes.settings]), so it has an address like every other screen. The
/// game options are in [Routes.gameModes].
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  /// One key per section, for the chips at the top to scroll to.
  static const _names = [
    'look',
    'play',
    'backup',
    'updates',
    'openings',
    'log',
    'support',
    'about',
  ];
  final _keys = {for (final n in _names) n: GlobalKey()};

  /// What the chip of the section [name] says.
  static String _chipLabel(String name) => switch (name) {
    'look' => tr.settingsLook,
    'play' => tr.settingsPlay,
    'backup' => tr.settingsBackup,
    'updates' => tr.settingsUpdates,
    'openings' => tr.settingsOpenings,
    'log' => tr.settingsLog,
    'support' => tr.settingsSupport,
    _ => tr.settingsAbout,
  };

  /// "app language": the phone's, or one of those on offer, each named in
  /// itself. Two to a row, so that the names fit a narrow phone.
  Widget _uiLanguage(ColorScheme c) {
    (String, bool, VoidCallback, Key) item(String? code) => (
      code == null ? tr.settingsAppLanguagePhone : uiLangNames[code] ?? code,
      appState.uiLang == code,
      () => appState.setUiLang(code),
      ValueKey('uilang-${code ?? 'phone'}'),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(tr.settingsAppLanguage),
        ),
        _seg(c, items: [item(null)]),
        for (var i = 0; i < enabledUiLangs.length; i += 2)
          _seg(
            c,
            items: [
              for (final code in enabledUiLangs.skip(i).take(2)) item(code),
            ],
          ),
      ],
    );
  }

  /// Scrolls to a section by its chip. A section that is not on the page (its
  /// step is closed, or its feature is off) is logged and left where it is.
  Future<void> _jump(String name) async {
    // the chip tapped is the one marked, even when the page cannot scroll far
    // enough to bring a short last section to the top (it stays marked until
    // the player scrolls by hand)
    setState(() {
      _pinned = name;
      _inView = name;
    });
    _reveal(name);
    try {
      final ctx = _keys[name]!.currentContext!;
      await Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 250),
      );
    } catch (e) {
      appLog.w('settings', 'scroll failed ${e.runtimeType}');
    }
  }

  /// The changelog again, whatever was seen.
  Future<void> _showChanges(BuildContext context) async {
    try {
      final lines = await loadChangelog();
      if (!context.mounted) return;
      // a build with no list (the web app) says so instead of doing nothing
      if (lines.isEmpty) {
        showToast(context, noChangelogText);
        return;
      }
      showChangelog(context, lines);
    } catch (e) {
      appLog.w('changelog', 'whats new failed ${e.runtimeType}');
    }
  }

  void _push(BuildContext context, String route) {
    try {
      Navigator.pushNamed(context, route);
    } catch (e) {
      appLog.w('settings', 'open failed ${e.runtimeType}');
    }
  }

  /// The section the chips mark as in view (the last one whose top has passed
  /// the head of the page).
  String _inView = 'look';

  /// Whether a section is on the page now (a closed step or an unsupported
  /// feature leaves its section, and so its chip, out).
  bool _present(String n) => switch (n) {
    'look' => appState.stepOpen('theme'),
    'backup' => appState.stepOpen('backup'),
    'updates' => updatesSupported,
    'openings' => PrecomputedLocal.supported,
    'support' => appState.stepOpen('support'),
    _ => true,
  };

  /// One key per chip, to bring the marked one into view in the row.
  final _chipKeys = {for (final n in _names) n: GlobalKey()};

  /// Scrolls the chip row so the marked chip is in view.
  void _reveal(String name) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        final ctx = _chipKeys[name]?.currentContext;
        if (ctx == null || !ctx.mounted) return;
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.5,
          duration: const Duration(milliseconds: 200),
        );
      } catch (e) {
        appLog.w('settings', 'chip reveal failed ${e.runtimeType}');
      }
    });
  }

  /// The chip tapped, kept marked until the player scrolls by hand.
  String? _pinned;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_spy);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// How far the page is into its last stretch, 0 to 1 at the foot. The short
  /// sections at the end (support, about) can never scroll up to the head of
  /// the page, so the line a section's top must pass moves down from the head
  /// to the foot of the page over the last half screen of scrolling: at the
  /// foot, the last section whose caption shows is the one marked.
  double _toFoot() {
    if (!_scroll.hasClients) return 0;
    final p = _scroll.position;
    if (!p.hasContentDimensions || p.maxScrollExtent <= 0) return 0;
    // never more than the whole scroll, so the top of the page is always 0
    final span = min(p.viewportDimension / 2, p.maxScrollExtent);
    if (span <= 0) return 0;
    return (1 - (p.maxScrollExtent - p.pixels) / span).clamp(0.0, 1.0);
  }

  void _spy() {
    if (_pinned != null) return;
    try {
      final box = context.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return;
      final top = box.localToGlobal(Offset.zero).dy;
      final line = top + 160 + _toFoot() * max(0, box.size.height - 48 - 160);
      var now = 'look';
      for (final n in _names.where(_present)) {
        final r = _keys[n]!.currentContext?.findRenderObject() as RenderBox?;
        if (r != null &&
            r.attached &&
            r.localToGlobal(Offset.zero).dy <= line) {
          now = n;
        }
      }
      if (now != _inView) {
        setState(() => _inView = now);
        _reveal(now);
      }
    } catch (e) {
      appLog.w('settings', 'scroll spy failed ${e.runtimeType}');
    }
  }

  /// The segmented track of the look card: the chosen one is the green.
  Widget _seg(
    ColorScheme c, {
    required List<(String, bool, VoidCallback, Key)> items,
    double? Function(int)? fontSize,
  }) {
    return Padding(
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(left: i == 0 ? 0 : 4),
                child: InkWell(
                  key: items[i].$4,
                  borderRadius: BorderRadius.circular(radiusInner),
                  onTap: items[i].$3,
                  child: Container(
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: items[i].$2
                          ? c.secondaryContainer
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(radiusInner),
                    ),
                    // (a long word in another language shrinks, not wraps)
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        items[i].$1,
                        style: TextStyle(
                          fontSize: fontSize?.call(i),
                          fontWeight: items[i].$2 ? FontWeight.bold : null,
                          color: items[i].$2
                              ? c.onSecondaryContainer
                              : c.onSurface,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// A row of a flat card with a switch.
  Widget _switchRow(
    ColorScheme c,
    String title,
    String hint,
    Key key,
    bool value,
    ValueChanged<bool>? onChanged,
  ) {
    return GroupedList(
      bare: true,
      rows: [
        GroupRow(
          title: Text(title),
          subtitle: Text(hint),
          trailing: KeyedSubtree(
            key: key,
            child: Switch(value: value, onChanged: onChanged),
          ),
        ),
      ],
    );
  }

  /// A guess as its tiles look without the colour-blind tiles, and with them.
  Widget _colourBlindPreview(ColorScheme c) {
    Widget mini(bool on) => Expanded(
      child: Column(
        children: [
          Theme(
            data: Theme.of(context)
                .copyWith(colorScheme: colourBlindTiles(c, on)),
            // narrower than its half on a very small phone
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                key: ValueKey('colourblind-preview-${on ? 'on' : 'off'}'),
                mainAxisSize: MainAxisSize.min,
                spacing: 3,
                children: [
                  for (final (ch, m) in const [
                    ('a', Mark.correct),
                    ('f', Mark.absent),
                    ('t', Mark.present),
                    ('e', Mark.absent),
                    ('r', Mark.absent),
                  ])
                    MarkTile(ch, mark: m, size: 26),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            on ? tr.settingsOn : tr.settingsOff,
            style: TextStyle(
              fontSize: 13,
              color: c.onSurface.withValues(alpha: dimAlpha),
            ),
          ),
        ],
      ),
    );
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
        child: Row(children: [mini(false), mini(true)]),
      ),
    );
  }

  /// Two boards as the squish switch leaves them: past rows thin or full.
  Widget _squishPreview(ColorScheme c, AppTones tones) {
    Widget board(List<Mark> marks) {
      Widget row(double h, List<Mark> m) => Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Row(
          children: [
            for (var i = 0; i < 5; i++)
              Expanded(
                child: Container(
                  height: h,
                  margin: EdgeInsets.only(right: i < 4 ? 3 : 0),
                  decoration: BoxDecoration(
                    color: i < m.length && m[i] != Mark.absent
                        ? markColors(c, m[i]).$1
                        : c.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                  child: i < m.length ? TileMark.onChip(c, m[i], 15) : null,
                ),
              ),
          ],
        ),
      );
      final h = appState.squish ? 15.0 : 26.0;
      return Expanded(
        child: Column(
          children: [
            row(h, marks),
            row(h, marks.reversed.toList()),
            row(26, const []),
          ],
        ),
      );
    }

    const g = Mark.correct, y = Mark.present, n = Mark.absent;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        children: [
          board([g, n, y, n, n]),
          const SizedBox(width: 10),
          board([y, n, n, g, n]),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final tones = tonesOf(context);
    return PageSheet(
      title: tr.settingsTitle,
      child: FlatGroups(
        child: ListenableBuilder(
          listenable: appState,
          builder: (context, _) {
            final canBlack = appState.themeMode != ThemeMode.light;
            return Column(
              children: [
                // the chips stay in view above the page
                Container(
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: c.outlineVariant)),
                  ),
                  child: _FadingRow(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    child: Row(
                      children: [
                        for (final name in _names.where(_present))
                          Padding(
                            key: _chipKeys[name],
                            padding: const EdgeInsets.only(right: 8),
                            child: InkWell(
                              key: ValueKey('settings-chip-$name'),
                              borderRadius: BorderRadius.circular(999),
                              onTap: () => _jump(name),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: _inView == name
                                      ? c.secondaryContainer
                                      : null,
                                  border: Border.all(
                                    color: _inView == name
                                        ? c.secondaryContainer
                                        : c.outline,
                                  ),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  _chipLabel(name),
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: _inView == name
                                        ? FontWeight.bold
                                        : null,
                                    color: _inView == name
                                        ? c.onSecondaryContainer
                                        : c.onSurface,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  // a plain column, so every section is built and a chip can
                  // always scroll to it
                  child: NotificationListener<ScrollStartNotification>(
                    onNotification: (n) {
                      // a drag by hand hands the marking back to the scroll
                      if (n.dragDetails != null && _pinned != null) {
                        _pinned = null;
                      }
                      return false;
                    },
                    child: SingleChildScrollView(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (appState.stepOpen('theme')) ...[
                            KeyedSubtree(
                              key: _keys['look'],
                              child: SectionLabel(tr.settingsLook, first: true),
                            ),
                            FlatCard(
                              children: [
                                _seg(
                                  c,
                                  items: [
                                    for (final (m, label) in [
                                      (ThemeMode.light, tr.settingsThemeLight),
                                      (ThemeMode.dark, tr.settingsThemeDark),
                                      (
                                        ThemeMode.system,
                                        tr.settingsThemeSystem,
                                      ),
                                    ])
                                      (
                                        label,
                                        appState.themeMode == m,
                                        () => appState.setup(themeMode: m),
                                        ValueKey('theme-${m.name}'),
                                      ),
                                  ],
                                ),
                                _switchRow(
                                  c,
                                  tr.settingsTrueBlack,
                                  tr.settingsTrueBlackHint,
                                  const ValueKey('black-switch'),
                                  appState.blackTheme,
                                  canBlack
                                      ? (on) => appState.setup(black: on)
                                      : null,
                                ),
                                _switchRow(
                                  c,
                                  tr.settingsContrast,
                                  tr.settingsContrastHint,
                                  const ValueKey('contrast-switch'),
                                  appState.contrast,
                                  appState.setContrast,
                                ),
                                Column(
                                  children: [
                                    _switchRow(
                                      c,
                                      tr.settingsColourBlind,
                                      tr.settingsColourBlindHint,
                                      const ValueKey('colourblind-switch'),
                                      appState.colourBlind,
                                      appState.setColourBlind,
                                    ),
                                    _colourBlindPreview(c),
                                  ],
                                ),
                                _seg(
                                  c,
                                  items: [
                                    for (var i = 0; i < 4; i++)
                                      (
                                        [
                                          tr.settingsTextSmall,
                                          tr.settingsTextNormal,
                                          tr.settingsTextLarge,
                                          tr.settingsTextHuge,
                                        ][i],
                                        appState.textSize == i,
                                        () => appState.setTextSize(i),
                                        ValueKey('textsize-$i'),
                                      ),
                                  ],
                                  fontSize: (i) =>
                                      const [captionSize, 14.0, 16.0, 19.0][i],
                                ),
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    12,
                                    16,
                                    12,
                                  ),
                                  child: Text(
                                    tr.settingsTextSizeNote,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: c.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                                if (enabledUiLangs.length > 1) _uiLanguage(c),
                              ],
                            ),
                          ],
                          KeyedSubtree(
                            key: _keys['play'],
                            child: SectionLabel(tr.settingsPlay),
                          ),
                          FlatCard(
                            children: [
                              GroupedList(
                                bare: true,
                                rows: [
                                  GroupRow(
                                    title: Text(tr.settingsVibrate),
                                    subtitle: Text(tr.settingsVibrateHint),
                                    trailing: Switch(
                                      key: const ValueKey('haptics-switch'),
                                      value: appState.haptics,
                                      onChanged: (on) {
                                        appState.setHaptics(on);
                                        // so the player feels what was just turned on
                                        if (on) Haptics.fire(Haptic.submit);
                                      },
                                    ),
                                  ),
                                  GroupRow(
                                    title: Text(tr.settingsSound),
                                    subtitle: Text(tr.settingsSoundHint),
                                    trailing: Switch(
                                      key: const ValueKey('sound-switch'),
                                      value: appState.sound,
                                      onChanged: (on) {
                                        appState.setSound(on);
                                        if (on) Sounds.crack();
                                      },
                                    ),
                                  ),
                                  // the web cannot schedule them: no row
                                  if (appState.stepOpen('reminders') &&
                                      Reminders.supported)
                                    GroupRow(
                                      key: const ValueKey(
                                        'settings-row-reminders',
                                      ),
                                      title: Text(tr.settingsReminders),
                                      subtitle: Text(tr.settingsRemindersHint),
                                      onTap: () =>
                                          _push(context, Routes.reminders),
                                    ),
                                  GroupRow(
                                    title: Text(tr.settingsSquish),
                                    subtitle: Text(tr.settingsSquishHint),
                                    trailing: Switch(
                                      key: const ValueKey('squish-switch'),
                                      value: appState.squish,
                                      onChanged: appState.setSquish,
                                    ),
                                  ),
                                ],
                              ),
                              _squishPreview(c, tones),
                            ],
                          ),
                          if (appState.stepOpen('backup')) ...[
                            KeyedSubtree(
                              key: _keys['backup'],
                              child: SectionLabel(tr.settingsBackup),
                            ),
                            const _SectionCard(child: _BackupSection()),
                          ],
                          if (updatesSupported) ...[
                            KeyedSubtree(
                              key: _keys['updates'],
                              child: SectionLabel(tr.settingsUpdates),
                            ),
                            const _SectionCard(child: UpdateSection()),
                          ],
                          if (PrecomputedLocal.supported) ...[
                            KeyedSubtree(
                              key: _keys['openings'],
                              child: SectionLabel(tr.settingsFasterOpenings),
                            ),
                            const _SectionCard(child: PrecomputedSection()),
                          ],
                          KeyedSubtree(
                            key: _keys['log'],
                            child: SectionLabel(tr.settingsLog),
                          ),
                          const _SectionCard(child: LogSection()),
                          if (appState.stepOpen('support')) ...[
                            KeyedSubtree(
                              key: _keys['support'],
                              child: SectionLabel(tr.settingsSupportLexodle),
                            ),
                            const _SectionCard(child: DonateSection()),
                          ],
                          KeyedSubtree(
                            key: _keys['about'],
                            child: SectionLabel(tr.settingsAbout),
                          ),
                          GroupedList(
                            rows: [
                              if (appState.stepOpen("what's new"))
                                GroupRow(
                                  key: const ValueKey('settings-row-whatsnew'),
                                  title: Text(tr.settingsWhatsNew),
                                  subtitle: Text(tr.settingsWhatsNewHint),
                                  onTap: () => _showChanges(context),
                                ),
                              GroupRow(
                                key: const ValueKey('licences-button'),
                                title: Text(tr.settingsAboutLicences),
                                onTap: () =>
                                    Navigator.pushNamed(context, Routes.about),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Download everything that is saved as a file, or restore it from one. On the
/// web this is the persistent storage: the browser's own can be cleared at any
/// time, and a file can be moved to another device.
/// A sideways scroller whose edges fade where more lies beyond.
class _FadingRow extends StatefulWidget {
  const _FadingRow({required this.child, required this.padding});
  final Widget child;
  final EdgeInsets padding;

  @override
  State<_FadingRow> createState() => _FadingRowState();
}

class _FadingRowState extends State<_FadingRow> {
  final _c = ScrollController();
  bool _left = false;
  bool _right = false;

  @override
  void initState() {
    super.initState();
    _c.addListener(_measure);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _measure() {
    try {
      if (!_c.hasClients) return;
      final p = _c.position;
      final l = p.pixels > 1;
      final r = p.pixels < p.maxScrollExtent - 1;
      if (l != _left || r != _right) {
        setState(() {
          _left = l;
          _right = r;
        });
      }
    } catch (e) {
      appLog.w('settings', 'chip fade failed ${e.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) {
    // re-measure when the row's size changes (text size, rotation)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _measure();
    });
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (r) {
        final f = r.width <= 0 ? 0.0 : 28 / r.width;
        // only the alpha matters to the mask
        final solid = Theme.of(context).colorScheme.onSurface;
        final clear = solid.withAlpha(0);
        return LinearGradient(
          colors: [clear, solid, solid, clear],
          stops: [0, _left ? f : 0, _right ? 1 - f : 1, 1],
        ).createShader(r);
      },
      child: SingleChildScrollView(
        controller: _c,
        scrollDirection: Axis.horizontal,
        padding: widget.padding,
        child: widget.child,
      ),
    );
  }
}

/// One section of the page: a hairline card around its contents.
class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => FlatCard(
    children: [Padding(padding: const EdgeInsets.all(12), child: child)],
  );
}

class _BackupSection extends StatefulWidget {
  const _BackupSection();

  @override
  State<_BackupSection> createState() => _BackupSectionState();
}

class _BackupSectionState extends State<_BackupSection> {
  /// The note under the buttons, as a function so that it follows a change of
  /// language.
  String Function()? _note;
  bool _error = false;
  bool _busy = false;

  /// A checked backup waiting for the player to say it may replace what is
  /// saved.
  Backup? _pending;

  /// The newest automatic backup kept in the app's own storage, if any.
  ({String name, String text})? _auto;

  @override
  void initState() {
    super.initState();
    _loadAuto();
  }

  Future<void> _loadAuto() async {
    final latest = await AutoBackup.latest();
    if (mounted) setState(() => _auto = latest);
  }

  /// Saves a backup to the Downloads folder now, without asking where.
  Future<void> _toDownloads() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _pending = null;
      _note = null;
    });
    try {
      final r = await AutoBackup.run(
        appState,
        downloads: true,
        label: 'manual',
      );
      if (!mounted) return;
      if (r.downloads) {
        _say(() => tr.settingsBackupSavedToDownloads(r.name));
      } else if (r.internal) {
        _say(() => tr.settingsBackupKeptInApp, error: true);
      } else {
        _say(() => tr.settingsBackupNotMade, error: true);
      }
      await _loadAuto();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Reads the latest automatic backup, for the player to confirm.
  void _readAuto() {
    final a = _auto;
    if (a == null) return;
    try {
      setState(() {
        _pending = parseBackup(a.text);
        _note = null;
      });
    } on FormatException {
      _say(() => tr.settingsBackupUnreadable, error: true);
    }
  }

  void _say(String Function() text, {bool error = false}) => setState(() {
    _note = text;
    _error = error;
  });

  Future<void> _download() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _pending = null;
      _note = null;
    });
    try {
      final saved = await saveBackupFile(appState);
      if (mounted) {
        _say(
          () => saved ? tr.settingsBackupSaved : tr.settingsBackupNothingSaved,
        );
      }
    } catch (e) {
      appLog.w('backup', 'could not save the file: ${e.runtimeType}');
      if (mounted) _say(() => tr.settingsBackupSaveFailed, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _upload() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _pending = null;
      _note = null;
    });
    try {
      final file = await BackupIO.current.pick();
      if (file == null) return; // cancelled
      final text = utf8.decode(file.bytes); // not text: a FormatException
      final backup = parseBackup(text);
      if (mounted) setState(() => _pending = backup);
    } on FormatException catch (e) {
      if (mounted) {
        _say(
          () => switch (e is BackupRefused ? e.problem : null) {
            BackupProblem.tooBig => tr.settingsBackupTooBig,
            // (with the part that is damaged, where the reader named one)
            BackupProblem.damaged =>
              '${tr.settingsBackupDamaged}'
                  '${RegExp(r' \(.*\)$').firstMatch(e.message)?[0] ?? ''}',
            BackupProblem.newer => tr.settingsBackupNewer,
            BackupProblem.notBackup || null => tr.settingsBackupNotLexodle,
          },
          error: true,
        );
      }
    } catch (e) {
      appLog.w('backup', 'could not read the file: ${e.runtimeType}');
      if (mounted) _say(() => tr.settingsBackupFileUnreadable, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _restore(Backup b) {
    appState.restore(
      settings: b.settings,
      stats: b.stats,
      ach: b.achievements,
      languages: b.languages,
      history: b.history,
      learn: b.learn,
      words: b.words,
      collected: b.collected,
      lex: b.lex,
      linkGames: b.linkGames,
    );
    setState(() {
      _pending = null;
      _error = false;
      final games = b.stats.played, levels = appState.unlockedCountAll;
      _note = () => tr.settingsBackupRestored(
        tr.settingsGames(games),
        tr.settingsLevels(levels),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final dim = TextStyle(fontSize: 13, color: c.onSurfaceVariant);
    final pending = _pending;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr.settingsBackupIntro, style: dim),
        const WikiLink(WikiPage.updatesAndSupport),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                key: const ValueKey('backup-download'),
                onPressed: _busy ? null : _download,
                child: Text(tr.settingsBackupDownload),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                key: const ValueKey('backup-upload'),
                onPressed: _busy ? null : _upload,
                child: Text(tr.settingsBackupUpload),
              ),
            ),
          ],
        ),
        // the phone's own Downloads copy; elsewhere "download" is the one way
        if (PlatformBackupFiles.supported) ...[
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              key: const ValueKey('backup-downloads'),
              onPressed: _busy ? null : _toDownloads,
              child: Text(tr.settingsBackupToDownloads),
            ),
          ),
        ],
        if (_auto != null) ...[
          const SizedBox(height: 10),
          Text(
            tr.settingsBackupLatestAuto(_auto!.name),
            key: const ValueKey('backup-auto-name'),
            style: dim,
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              key: const ValueKey('backup-restore-auto'),
              onPressed: _busy ? null : _readAuto,
              child: Text(tr.settingsBackupRestoreLatest),
            ),
          ),
        ],
        if (pending != null) ...[
          const SizedBox(height: 12),
          Text(
            tr.settingsBackupSummary(
              pending.exported.toIso8601String().substring(0, 10),
              tr.settingsGames(pending.stats.played),
              pending.stats.wins,
              tr.settingsLevels(pending.earned),
              tr.settingsGames(appState.stats.played),
              tr.settingsLevels(appState.unlockedCountAll),
            ),
            key: const ValueKey('backup-summary'),
            style: const TextStyle(fontSize: captionSize, height: 1.4),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  key: const ValueKey('backup-confirm'),
                  onPressed: () => _restore(pending),
                  child: Text(tr.settingsBackupReplace),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                key: const ValueKey('backup-cancel'),
                onPressed: () => setState(() => _pending = null),
                child: Text(tr.settingsBackupCancel),
              ),
            ],
          ),
        ],
        if (_note != null) ...[
          const SizedBox(height: 10),
          Text(
            _note!(),
            key: const ValueKey('backup-note'),
            style: TextStyle(
              fontSize: captionSize,
              color: _error ? c.error : c.secondary,
            ),
          ),
        ],
      ],
    );
  }
}
