/// Showing what a player has opened or has still to open: a row of tiles that
/// plays, the sheet of a locked one, the sheet after the purchase and the card
/// at the end of a game.
library;

import 'package:flutter/material.dart';

import '../app_log.dart';
import '../flip_reveal.dart';
import '../l10n/tr.dart';
import '../logic.dart' show Mark;
import '../main.dart';
import '../resizable_panel.dart';
import '../routes.dart';
import '../store.dart';
import '../tonal.dart';
import '../ui.dart';
import '../ui_kit.dart';
import 'ids.dart';
import 'look.dart';
import 'registry.dart';
import 'supporter.dart';
import 'unlock.dart';

/// The look tile [key] is drawn in.
TileLook lookOf(String key) {
  final i = tileItem(key);
  return TileLook(
    i.style == null ? null : tileStyles[i.style],
    i.texture ?? noTexture,
    tileLook.font,
  );
}

String progressText(TileUnlock u) {
  final p = unlockProgress(u);
  return p == null
      ? tr.settingsTilesNotYet
      : tr.settingsTilesProgress(p.unit, p.have, p.need);
}

/// A row of tiles that plays, from unassigned, when tapped (and, with [auto],
/// as it comes up, silently: a sound is the player's tap).
class PlayRow extends StatefulWidget {
  const PlayRow({
    super.key,
    required this.look,
    this.marks = const [Mark.absent, Mark.present, Mark.correct],
    this.size = 56,
    this.auto = false,
  });
  final TileLook look;
  final List<Mark?> marks;
  final double size;
  final bool auto;

  @override
  State<PlayRow> createState() => _PlayRowState();
}

class _PlayRowState extends State<PlayRow> {
  var _round = 0;
  var _blank = false;
  var _tapped = false;

  @override
  void initState() {
    super.initState();
    if (widget.auto) _play();
  }

  void _play() {
    // fresh tiles, unassigned, then the colours a frame later
    _round++;
    _blank = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _blank = false);
    });
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () => setState(() {
      _tapped = true;
      _play();
    }),
    // narrower than the card on a very small phone
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        key: ValueKey(_round),
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          for (final (i, m) in widget.marks.indexed)
            FlipReveal(
              value: _blank ? null : m,
              markOf: (v) => v as Mark?,
              look: widget.look,
              sounding: _tapped,
              delay: Duration(milliseconds: 90 * i),
              builder: (context, mark) => IgnorePointer(
                child: MarkTile(
                  'ftae'[i],
                  seed: tileSeed('play', i),
                  mark: mark as Mark?,
                  size: widget.size,
                  look: widget.look,
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// A box of the page's flat kind.
class TileBox extends StatelessWidget {
  const TileBox({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: tonesOf(context).s1,
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      borderRadius: BorderRadius.circular(radiusFlat),
    ),
    child: child,
  );
}

TextStyle _dim(BuildContext context) => TextStyle(
  fontSize: captionSize,
  color: Theme.of(context).colorScheme.onSurfaceVariant,
);

/// The sheet of the locked tile [key]: it plays, and says how it opens.
Future<void> showTileLock(
  BuildContext context,
  String key, {
  bool play = playStore,
}) => showAppSheet<void>(
  context,
  builder: (sheet) {
    final c = Theme.of(sheet).colorScheme;
    final u = unlockOf(key)!;
    Achievement? a;
    try {
      a = unlockAchievement(u);
    } catch (e) {
      appLog.w('tiles', 'an unlock could not be named: ${e.runtimeType}');
    }
    final p = unlockProgress(u);
    final i = tileItem(key);
    final buy = play && !Supporter.owned;
    final granted =
        grantedStyles.contains(i.style) || grantedTextures.contains(i.texture);
    var how = a?.description ?? '';
    if (buy) {
      how = granted ? tr.settingsTilesBuyAtOnce : tr.settingsTilesBuyThen(how);
    }
    return SheetFrame(
      title: tileName(key),
      note: i.style != null ? tr.settingsTilesStyle : tr.settingsTilesTexture,
      child: Column(
        spacing: 10,
        children: [
          PlayRow(look: lookOf(key), size: 64, auto: true),
          Text(tr.settingsTilesReplay, style: _dim(sheet)),
          TileBox(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Text(tr.settingsTilesHowTo(a?.title ?? ''), style: _dim(sheet)),
                Text(how, key: const ValueKey('tiles-how')),
                if (p != null)
                  LinearProgressIndicator(
                    value: p.have / p.need,
                    color: c.primary,
                  ),
                Text(progressText(u), style: _dim(sheet)),
              ],
            ),
          ),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              key: const ValueKey('tiles-how-close'),
              onPressed: () => Navigator.pop(sheet),
              child: Text(tr.settingsTilesClose),
            ),
          ),
        ],
      ),
    );
  },
);

/// After the purchase: all that opened with it, to take one of.
Future<void> showTileReveal(BuildContext context) async {
  final got = newTiles(play: true);
  if (got.isEmpty) return;
  final paid = got
      .where(
        (k) =>
            grantedStyles.contains(tileItem(k).style) ||
            grantedTextures.contains(tileItem(k).texture),
      )
      .length;
  await showAppSheet<void>(
    context,
    builder: (sheet) => SheetFrame(
      title: tr.settingsTilesNewForYou(got.length),
      note: tr.settingsTilesPaidEarned(paid, got.length - paid),
      child: LayoutBuilder(
        builder: (context, box) {
          final per = largerText(context) ? 2 : 4;
          final w = (box.maxWidth - 8 * (per - 1)) / per;
          return Column(
            spacing: 10,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final k in got)
                    SizedBox(
                      width: w,
                      child: InkWell(
                        key: ValueKey('tiles-take-$k'),
                        onTap: () {
                          useTile(k);
                          Navigator.pop(sheet);
                          showToast(context, tr.settingsTilesInUse);
                        },
                        child: Column(
                          spacing: 4,
                          children: [
                            IgnorePointer(
                              child: MarkTile(
                                'a',
                                mark: Mark.correct,
                                size: 48,
                                look: lookOf(k),
                              ),
                            ),
                            Text(
                              tileName(k),
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: captionSize),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              Text(tr.settingsTilesTapUse, style: _dim(context)),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(sheet),
                  child: Text(tr.settingsTilesLater),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
  appState.markTilesSeen(got);
}

/// The tiles a game that earned [earned] opened.
List<String> _openedBy(List<Achievement> earned, bool play) => [
  for (final k in lockableTiles)
    if (tileOpen(k, play: play))
      if (earned.any(
        (a) => a.id == unlockOf(k)!.$1 && a.level >= unlockOf(k)!.$2,
      ))
        k,
];

/// The end panel's part about tiles, or null when there is nothing to say: what
/// this game opened, or else how far the next one is.
Widget? tileUnlockSection(List<Achievement> earned, {bool play = playStore}) {
  try {
    if (play && !Supporter.owned) return null;
    if (_openedBy(earned, play).isEmpty && nextTile(play: play) == null) {
      return null;
    }
    return TileUnlockSection(
      earned,
      play: play,
      key: const ValueKey('tile-unlocks'),
    );
  } catch (e) {
    appLog.w('tiles', 'the unlocks could not be shown: ${e.runtimeType}');
    return null;
  }
}

class TileUnlockSection extends StatefulWidget {
  const TileUnlockSection(this.earned, {super.key, this.play = playStore});
  final List<Achievement> earned;
  final bool play;

  @override
  State<TileUnlockSection> createState() => _TileUnlockSectionState();
}

class _TileUnlockSectionState extends State<TileUnlockSection> {
  /// What this game opened that was new: a card stays once it is used.
  final _keys = <String>[];
  var _at = 0;
  var _later = false;
  final _used = <String>{};

  @override
  void initState() {
    super.initState();
    _take();
  }

  /// A game is recorded only once its analysis is in, which may be after the
  /// panel is up: what it earned then comes as a new list.
  @override
  void didUpdateWidget(TileUnlockSection old) {
    super.didUpdateWidget(old);
    if (!identical(old.earned, widget.earned)) _take();
  }

  void _take() {
    try {
      final fresh = [
        for (final k in _openedBy(widget.earned, widget.play))
          if (!_keys.contains(k) &&
              !appState.tilesSeen.contains(k) &&
              !appState.tilesAnnounced.contains(k))
            k,
      ];
      if (fresh.isEmpty) return;
      _keys.addAll(fresh);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_later) const PanelTall(true).dispatch(context);
      });
    } catch (e) {
      appLog.w('tiles', 'the new tiles could not be read: ${e.runtimeType}');
    }
  }

  /// A card that was up is not shown again.
  @override
  void dispose() {
    final keys = _keys;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => appState.markTilesAnnounced(keys),
    );
    super.dispose();
  }

  Widget _quiet(String text) => InkWell(
    key: const ValueKey('tiles-next'),
    onTap: () => Navigator.of(context).pushNamed(Routes.tiles),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Row(
        children: [
          Expanded(child: Text(text, style: _dim(context))),
          Icon(
            Icons.chevron_right,
            size: 20,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (_later) return _quiet(tr.settingsTilesWaiting);
    if (_keys.isEmpty) {
      final next = nextTile(play: widget.play);
      return next == null
          ? const SizedBox.shrink()
          : _quiet(
              tr.settingsTilesNextUnlock(
                tileName(next),
                progressText(unlockOf(next)!),
              ),
            );
    }
    final c = Theme.of(context).colorScheme;
    final k = _keys[_at];
    final texture = tileItem(k).texture != null;
    return GestureDetector(
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v == 0) return;
        setState(
          () => _at = (_at + (v < 0 ? 1 : -1)).clamp(0, _keys.length - 1),
        );
      },
      child: TileBox(
        child: Column(
          spacing: 8,
          children: [
            Text(
              texture ? tr.settingsTilesNewTexture : tr.settingsTilesNewStyle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: captionSize,
                letterSpacing: 2,
                color: c.primary,
              ),
            ),
            Text(
              tileName(k),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            PlayRow(key: ValueKey(k), look: lookOf(k), size: 48, auto: true),
            if (texture && appState.tileStyle != 0)
              Text(
                tr.settingsTilesSwitches,
                textAlign: TextAlign.center,
                style: _dim(context),
              ),
            if (_used.contains(k))
              Text(
                tr.settingsTilesInUse,
                style: TextStyle(fontSize: captionSize, color: c.secondary),
              )
            else
              Wrap(
                spacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton(
                    key: const ValueKey('tiles-use'),
                    onPressed: () {
                      useTile(k);
                      setState(() => _used.add(k));
                    },
                    child: Text(tr.settingsTilesUse),
                  ),
                  TextButton(
                    key: const ValueKey('tiles-later'),
                    onPressed: () {
                      appState.markTilesAnnounced(_keys);
                      const PanelTall(false).dispatch(context);
                      setState(() => _later = true);
                    },
                    child: Text(tr.settingsTilesLater),
                  ),
                ],
              ),
            if (_keys.length > 1)
              InkWell(
                key: const ValueKey('tiles-pager'),
                onTap: () => setState(() => _at = (_at + 1) % _keys.length),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      Text('${_at + 1}/${_keys.length}', style: _dim(context)),
                      for (var i = 0; i < _keys.length; i++)
                        CircleAvatar(
                          radius: 3,
                          backgroundColor: i == _at
                              ? c.primary
                              : tonesOf(context).s3,
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
