import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import 'after_dark_sheet.dart';
import 'app_log.dart';
import 'auto_backup.dart';
import 'backup.dart';
import 'changelog.dart';
import 'colour_vision.dart';
import 'donate.dart';
import 'google_account.dart';
import 'haptics.dart';
import 'l10n/tr.dart';
import 'log_section.dart';
import 'logic.dart' show Mark;
import 'main.dart';
import 'page_sheet.dart';
import 'precomputed_local.dart';
import 'precomputed_section.dart';
import 'reminders.dart' show Reminders;
import 'routes.dart';
import 'tiles/font_support.dart';
import 'tiles/ids.dart';
import 'tiles/look.dart';
import 'tiles/reveal.dart';
import 'tiles/supporter.dart';
import 'tiles/unlock.dart';
import 'settings_language.dart';
import 'settings_popup.dart';
import 'settings_squish.dart';
import 'sounds.dart';
import 'store.dart' show ThemeChoice;
import 'tonal.dart';
import 'ui.dart';
import 'ui_kit.dart';
import 'update_check.dart' show appVersion;
import 'update_section.dart';
import 'wiki_links.dart';
import 'words.dart';

/// The settings page: the language, appearance, play, app and data, and about.
/// Each group has its caption and its rows, and opens with its step of the
/// ladder. Language, squish, backup, updates, faster openings, log and support
/// open as popups over the page. Changes apply and are saved as they are made.
/// It is a route of its own ([Routes.settings]), so it has an address like
/// every other screen. The game options are in [Routes.gameModes].
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  Map<String, Language> _langs = const {};

  @override
  void initState() {
    super.initState();
    _loadLanguages();
  }

  /// For the flag and the names on the language card.
  Future<void> _loadLanguages() async {
    try {
      final ls = await WordBank.languages();
      if (mounted) setState(() => _langs = {for (final l in ls) l.code: l});
    } catch (e) {
      appLog.w('settings', 'languages not loaded ${e.runtimeType}');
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

  /// A popup that holds one of the sections.
  void _section(String Function() title, Widget section) => showSettingsPopup(
    context,
    (_) => SettingsPopup(
      title: title(),
      child: FlatCard(
        children: [Padding(padding: const EdgeInsets.all(12), child: section)],
      ),
    ),
  );

  /// The card on top: the language of the app and of the puzzles.
  Widget _languageCard(ColorScheme c) {
    final linked = appState.langsLinked;
    final code = appState.uiLang;
    final app = code == null
        ? tr.settingsAppLanguagePhone
        : uiLangNames[code] ?? code;
    final puzzles = _langs[appState.lang]?.name.toLowerCase() ?? appState.lang;
    final flag = linked
        ? (code == null ? null : _langs[code]?.flag)
        : _langs[appState.lang]?.flag;
    return Material(
      color: tonesOf(context).s1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radiusFlat),
        side: BorderSide(color: c.outlineVariant),
      ),
      child: InkWell(
        key: const ValueKey('settings-language'),
        borderRadius: BorderRadius.circular(radiusFlat),
        onTap: () => showSettingsPopup(context, (_) => const LanguagePopup()),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
          child: Row(
            children: [
              flag == null
                  ? const TonalTile('world')
                  : LeadTile(FlagBadge(flag, size: 22)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    OneLine(
                      linked ? tr.settingsLangBoth : tr.settingsLangSplit,
                      style: TextStyle(
                        fontSize: captionSize,
                        color: c.onSurfaceVariant,
                      ),
                    ),
                    OneLine(
                      linked ? app : '$app · $puzzles',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: c.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }

  /// A labelled control of the appearance card.
  Widget _field(ColorScheme c, String icon, String label, Widget child) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                TablerIcon(icon, size: 20, color: c.onSurfaceVariant),
                const SizedBox(width: 10),
                Expanded(
                  child: OneLine(
                    label,
                    style: TextStyle(
                      fontSize: captionSize,
                      color: c.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            child,
          ],
        ),
      );

  /// The vision [by] steps on from the one in force, round the five.
  void _stepVision(int by) {
    const all = ColourVision.values;
    appState.setColourVision(
      all[(appState.colourVision.index + by) % all.length],
    );
  }

  /// The swiper over the colour visions, with a guess drawn as it sees it.
  Widget _vision(ColorScheme c) {
    final v = appState.colourVision;
    final (name, sub) = switch (v) {
      ColourVision.off => (tr.settingsOff, tr.settingsVisionOffSub),
      ColourVision.deuteranopia => (
        tr.settingsVisionDeutan,
        tr.settingsVisionBlueAmber,
      ),
      ColourVision.protanopia => (
        tr.settingsVisionProtan,
        tr.settingsVisionBlueAmber,
      ),
      ColourVision.tritanopia => (
        tr.settingsVisionTritan,
        tr.settingsVisionTealRed,
      ),
      ColourVision.monochromacy => (
        tr.settingsVisionMono,
        tr.settingsVisionGreys,
      ),
    };
    return _swiper(
      c,
      id: 'vision',
      name: name,
      sub: sub,
      previous: tr.settingsVisionPrevious,
      next: tr.settingsVisionNext,
      step: _stepVision,
      at: v.index,
      count: ColourVision.values.length,
      below: ExcludeSemantics(
        child: Theme(
          data: Theme.of(context).copyWith(colorScheme: colourBlindTiles(c, v)),
          // narrower than the card on a very small phone
          child: const FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              key: ValueKey('vision-preview'),
              mainAxisSize: MainAxisSize.min,
              spacing: 3,
              children: [
                MarkTile('a', mark: Mark.correct, size: 26),
                MarkTile('f', mark: Mark.absent, size: 26),
                MarkTile('t', mark: Mark.present, size: 26),
                MarkTile('e', mark: Mark.absent, size: 26),
                MarkTile('r', mark: Mark.absent, size: 26),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// A choice stepped through by arrows or a swipe, a dot for each.
  Widget _swiper(
    ColorScheme c, {
    required String id,
    required String name,
    required String sub,
    required String previous,
    required String next,
    required void Function(int by) step,
    required int at,
    required int count,
    Widget? below,
  }) {
    Widget arrow(String key, IconData icon, String tip, int by) => IconButton(
      key: ValueKey(key),
      tooltip: tip,
      icon: Icon(icon, color: c.onSurfaceVariant),
      onPressed: () => step(by),
    );
    return GestureDetector(
      key: ValueKey('$id-swiper'),
      behavior: HitTestBehavior.opaque,
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v != 0) step(v < 0 ? 1 : -1);
      },
      child: Column(
        children: [
          Row(
            children: [
              arrow('$id-previous', Icons.chevron_left, previous, -1),
              Expanded(
                child: Column(
                  children: [
                    OneLine(
                      name,
                      key: ValueKey('$id-name'),
                      alignment: Alignment.center,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    // a list of languages wraps rather than shrinks
                    Text(
                      sub,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: captionSize,
                        color: c.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              arrow('$id-next', Icons.chevron_right, next, 1),
            ],
          ),
          ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 6,
                children: [
                  for (var i = 0; i < count; i++)
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i == at ? c.primary : tonesOf(context).s3,
                      ),
                    ),
                ],
              ),
            ),
          ),
          ?below,
        ],
      ),
    );
  }

  /// The languages [font] draws, or those it does not, whichever is shorter.
  String _fontLanguages(String font) {
    final yes = <String>[], no = <String>[];
    for (final l in _langs.values) {
      (fontSupports(font, l.code) ? yes : no).add(l.name.toLowerCase());
    }
    if (no.isEmpty) return tr.settingsTilesFontAll;
    return yes.length < no.length
        ? tr.settingsTilesFontOnly(yes.join(', '))
        : tr.settingsTilesFontNot(no.join(', '));
  }

  /// The app's font: the whole app's. A font without the letters of the
  /// language of the words, or of a Cyrillic interface, is left out.
  Widget _font(ColorScheme c) {
    final ids = [
      for (final id in tileFonts.keys)
        if (fontOffered(id, appState.lang, uiLocale.value.languageCode)) id,
    ];
    final at = ids.indexOf(fontInUse);
    return _swiper(
      c,
      id: 'font',
      name: tileFonts[ids[at]]!.name,
      sub: _fontLanguages(ids[at]),
      previous: tr.settingsTilesFontPrevious,
      next: tr.settingsTilesFontNext,
      step: (by) => appState.setTileFont(ids[(at + by) % ids.length]),
      at: at,
      count: ids.length,
    );
  }

  /// The tiles row: the tile in use; in the Play version before the purchase,
  /// the purchase.
  GroupRow _tilesRow(ColorScheme c) {
    if (playStore && !Supporter.owned) {
      return _goRow(
        'settings-row-tiles',
        'lock',
        tr.settingsTilesUnlock,
        tr.settingsTilesUnlockSub,
        () async {
          if (!Supporter.canBuy) return _push(context, Routes.tiles);
          if (await Supporter.buy() && mounted) await showTileReveal(context);
        },
      );
    }
    final look = tileLook;
    return GroupRow(
      key: const ValueKey('settings-row-tiles'),
      leading: IgnorePointer(
        child: ExcludeSemantics(
          child: MarkTile('a', mark: Mark.correct, size: 40, look: look),
        ),
      ),
      title: Text(tr.settingsTiles),
      subtitle: OneLine(
        [
          look.style?.name ?? tileStyleNames[0],
          if (look.texture != noTexture) look.texture,
        ].join(' · '),
      ),
      trailing: newTiles().isEmpty
          ? null
          : Semantics(
              key: const ValueKey('tiles-newdot'),
              label: tr.settingsTilesSomethingNew,
              child: CircleAvatar(radius: 4, backgroundColor: c.primary),
            ),
      onTap: () => _push(context, Routes.tiles),
    );
  }

  Widget _appearance(ColorScheme c) => FlatCard(
    children: [
      _field(
        c,
        'sun-high',
        tr.settingsTheme,
        SegmentTrack(
          items: [
            for (final (t, label) in [
              (ThemeChoice.light, tr.settingsThemeLight),
              (ThemeChoice.dark, tr.settingsThemeDark),
              (ThemeChoice.black, tr.settingsThemeBlack),
              (ThemeChoice.system, tr.settingsThemeSystem),
            ])
              (
                label,
                appState.themeChoice == t,
                () => appState.setThemeChoice(t),
                ValueKey('theme-${t.name}'),
              ),
          ],
        ),
      ),
      GroupedList(
        bare: true,
        rows: [
          _tilesRow(c),
          _switchRow(
            'contrast',
            tr.settingsContrast,
            tr.settingsContrastSub,
            const ValueKey('contrast-switch'),
            appState.contrast,
            appState.setContrast,
          ),
        ],
      ),
      _field(c, 'text-size', tr.settingsTilesFont, _font(c)),
      _field(
        c,
        'text-size',
        tr.settingsTextSize,
        SegmentTrack(
          items: [
            for (final (i, label) in [
              tr.settingsTextSmall,
              tr.settingsTextNormal,
              tr.settingsTextLarge,
              tr.settingsTextHuge,
            ].indexed)
              (
                label,
                appState.textSize == i,
                () => appState.setTextSize(i),
                ValueKey('textsize-$i'),
              ),
          ],
          sizes: const [captionSize, 14, 16, 19],
        ),
      ),
      _field(c, 'eye', tr.settingsColourBlind, _vision(c)),
    ],
  );

  /// A row with an icon and a switch; the whole row turns it.
  GroupRow _switchRow(
    String icon,
    String title,
    String sub,
    Key key,
    bool value,
    ValueChanged<bool> onChanged,
  ) => GroupRow(
    leading: TonalTile(icon),
    title: Text(title),
    subtitle: OneLine(sub),
    trailing: Switch(key: key, value: value, onChanged: onChanged),
    onTap: () => onChanged(!value),
    chevron: false,
  );

  /// A row that leads somewhere.
  GroupRow _goRow(
    String key,
    String icon,
    String title,
    String? sub,
    VoidCallback onTap,
  ) => GroupRow(
    key: ValueKey(key),
    leading: TonalTile(icon),
    title: Text(title),
    subtitle: sub == null ? null : OneLine(sub),
    onTap: onTap,
  );

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return PageSheet(
      title: tr.settingsTitle,
      child: FlatGroups(
        child: ListenableBuilder(
          listenable: Listenable.merge([appState, afterDark]),
          builder: (context, _) {
            final look = appState.stepOpen('theme');
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(pageMargin, 0, pageMargin, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (look && enabledUiLangs.length > 1) _languageCard(c),
                  if (look) ...[
                    SectionLabel(tr.settingsAppearance),
                    _appearance(c),
                  ],
                  SectionLabel(tr.settingsPlay),
                  GroupedList(
                    rows: [
                      _switchRow(
                        'device-mobile-vibration',
                        tr.settingsVibrate,
                        tr.settingsVibrateSub,
                        const ValueKey('haptics-switch'),
                        appState.haptics,
                        (on) {
                          appState.setHaptics(on);
                          // so the player feels what was just turned on
                          if (on) Haptics.fire(Haptic.submit);
                        },
                      ),
                      _switchRow(
                        'volume',
                        tr.settingsSound,
                        tr.settingsSoundSub,
                        const ValueKey('sound-switch'),
                        appState.sound,
                        (on) {
                          appState.setSound(on);
                          if (on) Sounds.crack();
                        },
                      ),
                      if (!playStore && GoogleAccount.offered)
                        _switchRow(
                          'candle',
                          tr.darkName,
                          tr.darkRow,
                          const ValueKey('after-dark-switch'),
                          afterDark.open,
                          (on) => unawaited(switchAfterDark(context, on: on)),
                        ),
                      // the web cannot schedule them: no row
                      if (appState.stepOpen('reminders') && Reminders.supported)
                        _goRow(
                          'settings-row-reminders',
                          'bell',
                          tr.settingsReminders,
                          tr.settingsRemindersSub,
                          () => _push(context, Routes.reminders),
                        ),
                      _goRow(
                        'settings-row-squish',
                        'arrows-minimize',
                        tr.settingsSquish,
                        squishSummary(),
                        () => showSettingsPopup(
                          context,
                          (_) => const SquishPopup(),
                        ),
                      ),
                    ],
                  ),
                  SectionLabel(tr.settingsData),
                  GroupedList(
                    rows: [
                      if (appState.stepOpen('backup'))
                        _goRow(
                          'settings-row-backup',
                          'archive',
                          tr.settingsBackup,
                          tr.settingsBackupSub,
                          () => _section(
                            () => tr.settingsBackup,
                            const _BackupSection(),
                          ),
                        ),
                      if (updatesSupported)
                        _goRow(
                          'settings-row-updates',
                          'refresh',
                          tr.settingsUpdates,
                          tr.helpUpdateVersion(appVersion),
                          () => _section(
                            () => tr.settingsUpdates,
                            const UpdateSection(),
                          ),
                        ),
                      if (PrecomputedLocal.supported)
                        _goRow(
                          'settings-row-openings',
                          'bolt',
                          tr.settingsFasterOpenings,
                          tr.settingsOpeningsSub,
                          () => _section(
                            () => tr.settingsFasterOpenings,
                            const PrecomputedSection(),
                          ),
                        ),
                      _goRow(
                        'settings-row-log',
                        'file-text',
                        tr.settingsLog,
                        tr.settingsLogSub,
                        () =>
                            _section(() => tr.settingsLog, const LogSection()),
                      ),
                    ],
                  ),
                  SectionLabel(tr.settingsAbout),
                  GroupedList(
                    rows: [
                      if (appState.stepOpen("what's new"))
                        _goRow(
                          'settings-row-whatsnew',
                          'sparkles',
                          tr.settingsWhatsNew,
                          null,
                          () => _showChanges(context),
                        ),
                      _goRow(
                        'licences-button',
                        'info-circle',
                        tr.settingsAboutLicences,
                        null,
                        () => _push(context, Routes.about),
                      ),
                      if (appState.stepOpen('support'))
                        _goRow(
                          'settings-row-support',
                          'heart',
                          tr.settingsSupportLexodle,
                          tr.settingsSupportSub,
                          () => _section(
                            () => tr.settingsSupportLexodle,
                            const DonateSection(),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'lexodle $appVersion',
                    key: const ValueKey('settings-version'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: captionSize,
                      color: c.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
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
    appSync.backupRestored();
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
