import 'package:flutter/material.dart';

import 'app_log.dart';
import 'flip_reveal.dart';
import 'l10n/tr.dart';
import 'logic.dart' show Mark;
import 'main.dart';
import 'page_sheet.dart';
import 'tiles/ids.dart';
import 'tiles/look.dart';
import 'tiles/registry.dart';
import 'tiles/supporter.dart';
import 'tiles/unlock.dart';
import 'tonal.dart';
import 'ui.dart';
import 'ui_kit.dart';

/// The tiles page, reached from settings: a row of tiles in the look in use,
/// every style, the plain tile's textures and the letter fonts. What is locked
/// says how it opens, on its card and in a toast. A choice applies and is saved
/// as it is made.
class TilesPage extends StatefulWidget {
  const TilesPage({super.key, this.play = playStore});

  /// Whether this is the Play version, with its purchase (a test sets it).
  final bool play;

  @override
  State<TilesPage> createState() => _TilesPageState();
}

class _TilesPageState extends State<TilesPage> {
  /// The colours of the preview's four tiles.
  final _marks = <Mark?>[Mark.correct, Mark.present, Mark.absent, null];

  /// The round a tap takes a tile, as in blind.
  static Mark? _next(Mark? m) => switch (m) {
    null => Mark.absent,
    Mark.absent => Mark.present,
    Mark.present => Mark.correct,
    Mark.correct => null,
  };

  /// The style that is drawn: a chosen one that is not open draws plain.
  int get _style =>
      styleOpen(appState.tileStyle, play: widget.play) ? appState.tileStyle : 0;

  /// What a locked style or texture says about opening it. [named] adds the
  /// achievement's name.
  String _how(TileUnlock? u, bool granted, {bool named = false}) {
    final buy = widget.play && !Supporter.owned;
    if (buy && granted) return tr.settingsTilesBuyAtOnce;
    var how = '';
    try {
      final a = u == null ? null : unlockAchievement(u);
      if (a != null) {
        how = named ? '${a.title}: ${a.description}' : a.description;
      }
    } catch (e) {
      appLog.w('tiles', 'an unlock could not be named: ${e.runtimeType}');
    }
    return buy ? tr.settingsTilesBuyThen(how) : how;
  }

  Widget _preview(ColorScheme c) => FlatCard(
    children: [
      Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            // narrower than the card on a very small phone
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  for (final (i, ch) in const ['t', 'i', 'l', 'e'].indexed)
                    FlipReveal(
                      value: _marks[i],
                      markOf: (v) => v as Mark?,
                      sounding: true,
                      duration: Flips.quick,
                      builder: (context, mark) => MarkTile(
                        ch,
                        key: ValueKey('tiles-preview-$i'),
                        mark: mark as Mark?,
                        size: 56,
                        onTap: () =>
                            setState(() => _marks[i] = _next(_marks[i])),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              tr.settingsTilesTry,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: captionSize,
                color: c.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    ],
  );

  /// A thing to choose: [chosen] has the accent's edge; a locked one has a
  /// lock and [how] it opens, and a tap on it says so in a toast.
  Widget _choice(
    ColorScheme c, {
    required Key key,
    required String name,
    required bool chosen,
    required bool locked,
    required VoidCallback onTap,
    Widget? sample,
    TextStyle? nameStyle,
    String? how,
    bool greyed = false,
  }) {
    final shape = BorderRadius.circular(radiusFlat);
    return Semantics(
      button: true,
      selected: chosen,
      child: Material(
        color: tonesOf(context).s1,
        shape: RoundedRectangleBorder(
          borderRadius: shape,
          side: BorderSide(
            color: chosen ? c.primary : c.outlineVariant,
            width: chosen ? 2 : 1,
          ),
        ),
        child: InkWell(
          key: key,
          borderRadius: shape,
          onTap: onTap,
          child: Opacity(
            opacity: greyed ? dimAlpha : 1,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (sample != null) ...[sample, const SizedBox(height: 8)],
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          style: const TextStyle(fontWeight: FontWeight.bold)
                              .merge(nameStyle),
                        ),
                      ),
                      if (locked)
                        Semantics(
                          label: tr.settingsTilesLocked,
                          child: TablerIcon(
                            'lock',
                            size: 16,
                            color: c.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                  if (how != null)
                    Text(
                      how,
                      style: TextStyle(
                        fontSize: captionSize,
                        color: c.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Three tiles of [look], grey to green; taps go to the card.
  Widget _sample(TileLook look) => IgnorePointer(
    child: ExcludeSemantics(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            MarkTile('a', mark: Mark.absent, size: 36, look: look),
            MarkTile('b', mark: Mark.present, size: 36, look: look),
            MarkTile('c', mark: Mark.correct, size: 36, look: look),
          ],
        ),
      ),
    ),
  );

  Widget _styleCard(ColorScheme c, int n) {
    final open = styleOpen(n, play: widget.play);
    final u = styleUnlocks[n];
    final granted = grantedStyles.contains(n);
    return _choice(
      c,
      key: ValueKey('tiles-style-$n'),
      name: tileStyleNames[n],
      chosen: _style == n,
      locked: !open,
      sample: _sample(TileLook(tileStyles[n], noTexture, tileLook.font)),
      how: open ? null : _how(u, granted),
      onTap: () => open
          ? appState.setTileStyle(n)
          : showToast(context, _how(u, granted, named: true)),
    );
  }

  Widget _textureCard(ColorScheme c, String name) {
    final plain = _style == 0;
    final open = textureOpen(name, play: widget.play);
    final u = textureUnlocks[name];
    final granted = grantedTextures.contains(name);
    return _choice(
      c,
      key: ValueKey('tiles-texture-$name'),
      name: name == noTexture ? tr.settingsTilesNoTexture : name,
      chosen: plain && (open ? appState.tileTexture : noTexture) == name,
      locked: !open,
      greyed: !plain,
      sample: _sample(TileLook(null, name, tileLook.font)),
      how: open ? null : _how(u, granted),
      onTap: () {
        if (!open) {
          showToast(context, _how(u, granted, named: true));
        } else if (!plain) {
          showToast(context, tr.settingsTilesOnlyPlain);
        } else {
          // a kept choice of a style that is not open gives way
          appState.setTileStyle(0);
          appState.setTileTexture(name);
        }
      },
    );
  }

  Widget _fontCard(ColorScheme c, String id) {
    final font = tileFonts[id]!;
    return _choice(
      c,
      key: ValueKey('tiles-font-$id'),
      // a font's own name, drawn in it
      name: font.name,
      nameStyle: TextStyle(fontFamily: font.family),
      chosen:
          (tileFonts.containsKey(appState.tileFont)
              ? appState.tileFont
              : defaultTileFont) ==
          id,
      locked: false,
      onTap: () => appState.setTileFont(id),
    );
  }

  /// Two cards on a line, both as high as the taller.
  Widget _pair(Widget a, Widget? b) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Expanded(child: a),
          Expanded(child: b ?? const SizedBox()),
        ],
      ),
    ),
  );

  /// The rows of a grid of [items], built as they scroll into view.
  List<Widget Function()> _grid<T>(List<T> items, Widget Function(T) card) => [
    for (var i = 0; i < items.length; i += 2)
      () => _pair(
        card(items[i]),
        i + 1 < items.length ? card(items[i + 1]) : null,
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return PageSheet(
      title: tr.settingsTiles,
      child: ListenableBuilder(
        listenable: appState,
        builder: (context, _) {
          final rows = <Widget Function()>[
            () => _preview(c),
            if (widget.play && Supporter.canBuy)
              () => Padding(
                padding: const EdgeInsets.only(top: 8),
                child: FilledButton(
                  key: const ValueKey('tiles-buy'),
                  onPressed: () async {
                    await Supporter.buy();
                    if (mounted) setState(() {});
                  },
                  child: Text(tr.settingsTilesBuy),
                ),
              ),
            () => SectionLabel(tr.settingsTilesStyle),
            ..._grid([
              for (var n = 0; n < tileStyleNames.length; n++) n,
            ], (n) => _styleCard(c, n)),
            () => SectionLabel(tr.settingsTilesTexture),
            if (_style != 0)
              () => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  tr.settingsTilesOnlyPlain,
                  style: TextStyle(
                    fontSize: captionSize,
                    color: c.onSurfaceVariant,
                  ),
                ),
              ),
            ..._grid(tileTextureNames, (t) => _textureCard(c, t)),
            () => SectionLabel(tr.settingsTilesFont),
            for (final id in tileFonts.keys)
              () => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _fontCard(c, id),
              ),
          ];
          return ListView.builder(
            key: const ValueKey('tiles-list'),
            padding: const EdgeInsets.fromLTRB(pageMargin, 0, pageMargin, 32),
            itemCount: rows.length,
            itemBuilder: (context, i) => rows[i](),
          );
        },
      ),
    );
  }
}
