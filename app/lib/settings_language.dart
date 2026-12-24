import 'package:flutter/material.dart';

import 'app_log.dart';
import 'l10n/tr.dart';
import 'language_sheet.dart';
import 'language_switch.dart';
import 'main.dart';
import 'settings_popup.dart';
import 'tonal.dart';
import 'ui.dart';
import 'ui_kit.dart';
import 'words.dart';

/// The popup of the language card: one language for the app and its puzzles,
/// or, with the two apart, one list for each.
class LanguagePopup extends StatefulWidget {
  const LanguagePopup({super.key});

  @override
  State<LanguagePopup> createState() => _LanguagePopupState();
}

class _LanguagePopupState extends State<LanguagePopup> {
  List<Language> _langs = WordBank.loadedLanguages ?? const [];
  bool _puzzles = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final ls = await WordBank.languages();
      if (mounted) setState(() => _langs = ls);
    } catch (e) {
      appLog.w('language', 'popup list failed ${e.runtimeType}');
    }
  }

  /// Switches the puzzles to [code] if there are words in it, ticking it for
  /// the sliders.
  Future<void> _switchPuzzles(String code) async {
    final langs = await WordBank.languages();
    if (!langs.any((l) => l.code == code)) return;
    appState.setPlayLang(code, true);
    await switchLanguage(code);
  }

  /// The first of the phone's languages the app has words for, or null.
  Future<String?> _phoneWords() async {
    final codes = {for (final l in await WordBank.languages()) l.code};
    for (final l in WidgetsBinding.instance.platformDispatcher.locales) {
      if (codes.contains(l.languageCode)) return l.languageCode;
    }
    return null;
  }

  /// One language for both: [code], or the phone's when null.
  Future<void> _pickBoth(String? code) async {
    try {
      appState.setUiLang(code);
      final puzzles = code ?? await _phoneWords();
      if (puzzles != null) await _switchPuzzles(puzzles);
      // (the switch names the app's language: put "same as phone" back)
      if (code == null) appState.setUiLang(null);
    } catch (e) {
      appLog.w('language', 'pick failed ${e.runtimeType}');
    }
  }

  void _pickApp(String? code) {
    try {
      appState.setUiLang(code);
    } catch (e) {
      appLog.w('language', 'app pick failed ${e.runtimeType}');
    }
  }

  Future<void> _pickPuzzles(String code) async {
    try {
      await _switchPuzzles(code);
    } catch (e) {
      appLog.w('language', 'puzzle pick failed ${e.runtimeType}');
    }
  }

  void _link(bool on) {
    try {
      appState.setLangsLinked(on);
      if (on) setState(() => _puzzles = false);
    } catch (e) {
      appLog.w('language', 'link failed ${e.runtimeType}');
    }
  }

  GroupRow _row(
    ColorScheme c, {
    required String key,
    required Widget leading,
    required String name,
    String? sub,
    required bool selected,
    required VoidCallback onTap,
  }) => GroupRow(
    key: ValueKey(key),
    leading: LeadTile(leading),
    title: Text(name),
    subtitle: sub == null ? null : OneLine(sub),
    selected: selected,
    trailing: selected
        ? Icon(Icons.check, size: 22, color: c.onSecondaryContainer)
        : null,
    chevron: false,
    onTap: onTap,
  );

  /// A language as a row: its own name and, under it, its English one.
  GroupRow _language(
    ColorScheme c,
    String key,
    String code,
    Language? l, {
    required bool selected,
    required VoidCallback onTap,
  }) {
    final name = uiLangNames[code] ?? l?.name.toLowerCase() ?? code;
    final english = l?.wikt.toLowerCase();
    return _row(
      c,
      key: key,
      leading: l == null
          ? const SizedBox(width: 22)
          : FlagBadge(l.flag, size: 22),
      name: name,
      sub: english == name ? null : english,
      selected: selected,
      onTap: onTap,
    );
  }

  Widget _tab(ColorScheme c, String key, String label, bool on, bool puzzles) =>
      Expanded(
        child: Semantics(
          selected: on,
          button: true,
          child: InkWell(
            key: ValueKey(key),
            borderRadius: BorderRadius.circular(radiusInner),
            onTap: () => setState(() => _puzzles = puzzles),
            child: Container(
              height: 42,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: on ? c.secondaryContainer : Colors.transparent,
                borderRadius: BorderRadius.circular(radiusInner),
              ),
              child: OneLine(
                label,
                alignment: Alignment.center,
                style: TextStyle(
                  fontWeight: on ? FontWeight.bold : null,
                  color: on ? c.onSecondaryContainer : c.onSurface,
                ),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: appState, builder: (context, _) => _body());

  Widget _body() {
    final c = Theme.of(context).colorScheme;
    final linked = appState.langsLinked;
    final puzzles = !linked && _puzzles;
    final byCode = {for (final l in _langs) l.code: l};
    final ui = appState.uiLang;
    final rows = puzzles
        ? [
            for (final l in _langs)
              _language(
                c,
                'puzzlelang-${l.code}',
                l.code,
                l,
                selected: appState.lang == l.code,
                onTap: () => _pickPuzzles(l.code),
              ),
          ]
        : [
            _row(
              c,
              key: 'uilang-phone',
              leading: TablerIcon('device-mobile', size: 22, color: c.primary),
              name: tr.settingsAppLanguagePhone,
              selected: ui == null,
              onTap: () => linked ? _pickBoth(null) : _pickApp(null),
            ),
            for (final code in enabledUiLangs)
              _language(
                c,
                'uilang-$code',
                code,
                byCode[code],
                selected: ui == code,
                onTap: () => linked ? _pickBoth(code) : _pickApp(code),
              ),
          ];
    return SettingsPopup(
      title: tr.homeLanguage,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GroupedList(
            rows: [
              GroupRow(
                title: Text(tr.settingsLangOne),
                subtitle: OneLine(tr.settingsLangOneSub),
                trailing: Switch(
                  key: const ValueKey('lang-linked'),
                  value: linked,
                  onChanged: _link,
                ),
                onTap: () => _link(!linked),
                chevron: false,
              ),
            ],
          ),
          if (!linked) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: tonesOf(context).s1,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                spacing: 3,
                children: [
                  _tab(
                    c,
                    'lang-tab-app',
                    '${tr.settingsLangTabApp} · '
                        '${ui ?? tr.settingsLangPhoneShort}',
                    !puzzles,
                    false,
                  ),
                  _tab(
                    c,
                    'lang-tab-puzzles',
                    '${tr.settingsLangTabPuzzles} · ${appState.lang}',
                    puzzles,
                    true,
                  ),
                ],
              ),
            ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
            child: OneLine(
              linked
                  ? tr.settingsLangLedeBoth
                  : puzzles
                  ? tr.settingsLangLedePuzzles
                  : tr.settingsLangLedeApp,
              style: TextStyle(
                fontSize: captionSize,
                color: c.onSurfaceVariant,
              ),
            ),
          ),
          if (linked || puzzles) ...[
            const SizedBox(height: 10),
            GroupedList(
              rows: [
                GroupRow(
                  key: const ValueKey('lang-switcher'),
                  leading: const LanguagesCollage(),
                  title: Text(tr.settingsSwitcher),
                  subtitle: OneLine(tr.settingsSwitcherSub),
                  onTap: () => showLanguagesChooser(context),
                ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          GroupedList(rows: rows),
        ],
      ),
    );
  }
}
