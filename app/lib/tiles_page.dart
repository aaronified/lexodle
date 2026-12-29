import 'package:flutter/material.dart';

import 'l10n/tr.dart';
import 'logic.dart' show Mark;
import 'main.dart';
import 'page_sheet.dart';
import 'tiles/ids.dart';
import 'tiles/look.dart';
import 'tiles/registry.dart';
import 'tiles/reveal.dart';
import 'tiles/supporter.dart';
import 'tiles/unlock.dart';
import 'tonal.dart';
import 'ui.dart';
import 'ui_kit.dart';

/// The tiles page, reached from settings: a row of tiles in the look in use,
/// which plays when tapped, over a grid of the styles or the plain tile's
/// textures, the open ones first. A locked one opens a sheet that says how to
/// open it. A choice applies and is saved as it is made.
class TilesPage extends StatefulWidget {
  const TilesPage({super.key, this.play = playStore});

  /// Whether this is the Play version, with its purchase (a test sets it).
  final bool play;

  @override
  State<TilesPage> createState() => _TilesPageState();
}

class _TilesPageState extends State<TilesPage> {
  var _textures = false;

  /// The style that is drawn: a chosen one that is not open draws plain.
  int get _style =>
      styleOpen(appState.tileStyle, play: widget.play) ? appState.tileStyle : 0;

  String get _texture =>
      _style == 0 && textureOpen(appState.tileTexture, play: widget.play)
      ? appState.tileTexture
      : noTexture;

  /// What was new on the page has been seen once it is left.
  @override
  void dispose() {
    final seen = newTiles(play: widget.play);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => appState.markTilesSeen(seen),
    );
    super.dispose();
  }

  Widget _preview(ColorScheme c) => TileBox(
    child: Column(
      spacing: 8,
      children: [
        PlayRow(
          key: const ValueKey('tiles-preview'),
          look: TileLook(tileLook.style, tileLook.texture, tileLook.font),
          marks: const [Mark.absent, Mark.present, Mark.correct, null],
        ),
        Text(
          tr.settingsTilesTapPlay(
            [
              tileStyleNames[_style],
              if (_texture != noTexture) _texture,
            ].join(' · '),
          ),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: captionSize, color: c.onSurfaceVariant),
        ),
      ],
    ),
  );

  /// One tile to choose: [key] is its stored key, null for no texture.
  Widget _cell(ColorScheme c, String? key) {
    final item = key == null ? null : tileItem(key);
    final texture = key == null ? noTexture : item!.texture;
    final style = item?.style;
    final open = key == null || style == 0 || tileOpen(key, play: widget.play);
    final name = texture == noTexture
        ? tr.settingsTilesNoTexture
        : style != null
        ? tileStyleNames[style]
        : texture!;
    final chosen = style != null
        ? _style == style
        : _style == 0 && _texture == texture;
    final isNew =
        key != null && style != 0 && open && !appState.tilesSeen.contains(key);
    final look = TileLook(
      style == null ? null : tileStyles[style],
      texture ?? noTexture,
      tileLook.font,
    );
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
          key: ValueKey(
            style != null ? 'tiles-style-$style' : 'tiles-texture-$texture',
          ),
          borderRadius: shape,
          onTap: () {
            if (!open) {
              showTileLock(context, key, play: widget.play);
            } else if (style != null) {
              appState.setTileStyle(style);
              if (key != null && style != 0) appState.markTilesSeen([key]);
            } else {
              // a kept choice of a style that is not open gives way
              appState.setTileStyle(0);
              appState.setTileTexture(texture!);
              if (key != null) appState.markTilesSeen([key]);
            }
          },
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 5,
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Opacity(
                          opacity: open ? 1 : .35,
                          child: IgnorePointer(
                            child: ExcludeSemantics(
                              child: MarkTile(
                                'a',
                                mark: Mark.correct,
                                size: 56,
                                look: look,
                              ),
                            ),
                          ),
                        ),
                        if (!open)
                          Positioned(
                            right: -5,
                            bottom: -5,
                            child: Semantics(
                              label: tr.settingsTilesLocked,
                              child: CircleAvatar(
                                radius: 12,
                                backgroundColor: tonesOf(context).s3,
                                child: TablerIcon(
                                  'lock',
                                  size: 14,
                                  color: c.onSurface,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    SizedBox(
                      width: double.infinity,
                      child: Text(
                        name,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: captionSize),
                      ),
                    ),
                    if (!open)
                      Text(
                        progressText(unlockOf(key)!),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: captionSize,
                          color: c.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              if (isNew)
                Positioned(
                  top: 4,
                  right: 4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      color: c.primary,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      tr.settingsTilesNew,
                      style: TextStyle(
                        fontSize: captionSize,
                        color: c.onPrimary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// The rows of the grid, the open ones first, built as they scroll into view.
  List<Widget Function()> _grid(ColorScheme c, int per) {
    final all = <String?>[
      if (_textures) ...[
        null,
        for (final t in textureUnlocks.keys) 't$t',
      ] else
        for (var n = 0; n < tileStyleNames.length; n++) 's$n',
    ];
    bool open(String? k) =>
        k == null || k == 's0' || tileOpen(k, play: widget.play);
    final items = [...all.where(open), ...all.where((k) => !open(k))];
    return [
      for (var i = 0; i < items.length; i += per)
        () => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                for (var j = i; j < i + per; j++)
                  Expanded(
                    child: j < items.length
                        ? _cell(c, items[j])
                        : const SizedBox(),
                  ),
              ],
            ),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    // at large text the preview scrolls with the grid, which has two columns
    final big = largerText(context);
    return PageSheet(
      title: tr.settingsTiles,
      child: ListenableBuilder(
        listenable: appState,
        builder: (context, _) {
          // textures go on the plain style only
          if (_style != 0) _textures = false;
          final top = <Widget>[
            _preview(c),
            if (widget.play && Supporter.canBuy)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: FilledButton(
                  key: const ValueKey('tiles-buy'),
                  onPressed: () async {
                    if (await Supporter.buy() && context.mounted) {
                      await showTileReveal(context);
                    }
                    if (mounted) setState(() {});
                  },
                  child: Text(tr.settingsTilesBuy),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: SegmentTrack(
                dimmed: _style == 0 ? null : 1,
                items: [
                  (
                    tr.settingsTilesStyles,
                    !_textures,
                    () => setState(() => _textures = false),
                    const ValueKey('tiles-tab-styles'),
                  ),
                  (
                    tr.settingsTilesTextures,
                    _textures,
                    () => _style == 0
                        ? setState(() => _textures = true)
                        : showToast(context, tr.settingsTilesOnlyPlain),
                    const ValueKey('tiles-tab-textures'),
                  ),
                ],
              ),
            ),
            if (_style != 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  tr.settingsTilesWhy,
                  style: TextStyle(
                    fontSize: captionSize,
                    color: c.onSurfaceVariant,
                  ),
                ),
              ),
          ];
          final rows = [
            if (big)
              for (final w in top) () => w,
            ..._grid(c, big ? 2 : 3),
          ];
          final list = ListView.builder(
            key: const ValueKey('tiles-list'),
            padding: const EdgeInsets.fromLTRB(pageMargin, 0, pageMargin, 32),
            itemCount: rows.length,
            itemBuilder: (context, i) => rows[i](),
          );
          if (big) return list;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: pageMargin),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: top,
                ),
              ),
              Expanded(child: list),
            ],
          );
        },
      ),
    );
  }
}
