/// The images of the materials, and the plain tile's textures: each material's
/// own build (weave, grain, veins) with its photograph over it.
library;

import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_log.dart';
import '../tonal.dart' show tileLight, tileShadow;
import 'draw.dart';
import 'face.dart';

/// The materials, loaded when first drawn: `assets/tiles/textures/NAME_light
/// .png` and `_dark.png`, white and black with the grain in the alpha. A tile
/// repaints when one arrives ([TileImages] is its painter's repaint).
class TileImages extends ChangeNotifier {
  TileImages._();
  static final instance = TileImages._();

  final _images = <String, ui.Image?>{};
  final _shaders = <(String, int), ui.Shader>{};
  final _loading = <Future<void>>{};

  /// How many images have come: a drawing kept from before the last one is out
  /// of date.
  int get arrived => _arrived;
  var _arrived = 0;

  /// How often a drawing went without an image that had not come.
  int get lacked => _lacked;
  var _lacked = 0;

  /// Done when every image asked for so far has come (for tests).
  Future<void> get settled => Future.wait(_loading.toList());

  /// The materials that read the same mirrored: no slant and no relief, so the
  /// light and the grain stay as they are.
  static const _mirrors = {
    'canvas',
    'concrete',
    'granite',
    'marble',
    'matte',
    'paper',
    'wood',
  };

  /// Side [side] (0 light, 1 dark) of [name] for the tile of [seed]; null
  /// while it loads or when it cannot. Each tile takes its own crop, four
  /// fifths of the image each way, to the 100 unit box, and mirrored for some
  /// where the material allows it. The crop stays inside the image, so no seam
  /// of the repeat crosses a tile. Both sides of a material are cut alike.
  ui.Shader? shader(String name, int side, int seed) {
    final key = '${name}_${side == 0 ? 'light' : 'dark'}';
    if (!_images.containsKey(key)) {
      _images[key] = null;
      final loading = _load(key);
      _loading.add(loading);
      unawaited(loading.whenComplete(() => _loading.remove(loading)));
    }
    final image = _images[key];
    if (image == null) {
      _lacked++;
      return null;
    }
    final r = rnd(seed % 1000003 * 48271 + name.length);
    r();
    r();
    final x = (r() * 6).floor(), y = (r() * 6).floor();
    final mirror = _mirrors.contains(name) && r() < .5;
    return _shaders[(key, x + 6 * y + (mirror ? 36 : 0))] ??= ui.ImageShader(
      image,
      TileMode.repeated,
      TileMode.repeated,
      (Matrix4.identity()
            ..translateByDouble(mirror ? 100 + x * 5 : -x * 5, -y * 5, 0, 1)
            ..scaleByDouble(
              (mirror ? -125 : 125) / image.width,
              125 / image.height,
              1,
              1,
            ))
          .storage,
      filterQuality: FilterQuality.medium,
    );
  }

  Future<void> _load(String key) async {
    try {
      final data = await rootBundle.load('assets/tiles/textures/$key.png');
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      _images[key] = (await codec.getNextFrame()).image;
      _arrived++;
      notifyListeners();
    } catch (e) {
      appLog.w('tiles', 'a texture could not be loaded: ${e.runtimeType}');
    }
  }
}

/// Each texture: its material image and whether it catches the light.
const _textures = {
  'cotton': ('cotton', false),
  'linen': ('linen', false),
  'canvas': ('canvas', false),
  'cardboard': ('paper-photo', false),
  'denim': ('denim', false),
  'wool': ('wool', false),
  'walnut': ('wood', true),
  'leather': ('leather-021', true),
  'granite': ('granite', true),
  'marble': ('marble', true),
  'brushed metal': ('brushed', true),
};

/// The plain tile's body with texture [name], coloured or unassigned.
void paintTextured(TileCanvas t, String name) {
  final f = t.face;
  final p = f.palette;
  final spec = _textures[name];
  final base = f.blank ? p.blank : f.f;
  final shape = rrect(0, 0, 100, 100, 10 * f.u);
  t.fill(shape, base, raw: true);
  if (f.blank) t.line(shape, p.faint, f.edgeWidth);
  if (spec == null) return;
  t.clip(shape, () => paintTextureOver(t, name));
  if (spec.$2) {
    t.line(
      svg('M6 32V14Q6 6 14 6H42'),
      mix(
        base,
        tileLight,
        f.x && p.dark ? .14 : (p.dark && f.blank ? .16 : .6),
      ),
      3.2,
      opacity: .8,
    );
  }
}

/// Texture [name] alone, over the whole box, at [strength] of what the letter's
/// contrast allows.
void paintTextureOver(TileCanvas t, String name, {double strength = 1}) {
  final f = t.face;
  final p = f.palette;
  final spec = _textures[name];
  if (spec == null) return;
  final base = f.blank ? p.blank : f.f;
  const white = tileLight, black = tileShadow;
  final (side, a, b) = f.blank
      ? (p.dark ? (0, .085, .2) : (1, .11, .3))
      : grain(f);
  final Color hi, lo;
  if (f.blank) {
    hi = mix(base, p.dark ? white : black, p.dark ? .11 : .07);
    lo = mix(base, black, p.dark ? .45 : .16);
  } else {
    hi = mix(base, white, (side == 0 ? a : b) * .62 * strength);
    lo = mix(base, black, (side == 0 ? b : a) * .62 * strength);
  }
  _weave(t, name, hi, lo);
  t.over(rrect(0, 0, 100, 100), spec.$1, side, a * .45 * strength);
  t.over(rrect(0, 0, 100, 100), spec.$1, 1 - side, b * .45 * strength);
}

/// Each material's own build, in the two tones the letter's contrast allows.
/// Each tile has its own: the grain's strokes are drawn afresh, and a regular
/// weave is cut at another place.
void _weave(TileCanvas t, String name, Color hi, Color lo) {
  final seed = name.length * 97 + name.codeUnitAt(0) + t.face.seed % 1000003;
  final r = rnd(seed * 48271);
  r();
  r();
  double n(num v, [num m = 1]) => v + r() * m;
  void l(String d, Color c, double w, [List<double>? dash]) =>
      t.line(svg(d), c, w, dash: dash);
  // a path of numbers that differ by tile: parsed each time, never kept
  void own(Path p, Color c, double w) => t.line(p, c, w);
  // draws [body] moved by up to one period of the weave
  void shifted(double px, double py, VoidCallback body) {
    t.canvas.save();
    t.canvas.translate(r() * px, r() * py);
    body();
    t.canvas.restore();
  }

  switch (name) {
    case 'cotton':
      shifted(8.6, 17.2, () {
        for (var y = -2; y < 12; y++) {
          for (var x = -2; x < 12; x++) {
            t.circle(
              x * 8.6 + 2 + (y % 2) * 4.3,
              y * 8.6 + 3,
              1.7,
              (x + y).isOdd ? hi : lo,
            );
          }
        }
      });
    case 'linen':
      for (var j = 0; j < 16; j++) {
        final y = n(j * 6.4, 2);
        own(
          Path()
            ..moveTo(0, y)
            ..lineTo(100, y),
          j % 3 > 0 ? hi : lo,
          n(.6, 2),
        );
      }
      for (var j = 0; j < 9; j++) {
        final x = n(j * 11.5, 3);
        own(
          Path()
            ..moveTo(x, 0)
            ..lineTo(x, 100),
          j.isOdd ? lo : hi,
          n(.5, 1.4),
        );
      }
      for (var j = 0; j < 9; j++) {
        final x = n(0, 80), y = n(4, 92);
        own(
          Path()
            ..moveTo(x, y)
            ..relativeLineTo(n(8, 14), 0),
          lo,
          3.4,
        );
      }
    case 'canvas':
      shifted(34, 34, () {
        for (var y = -2; y < 6; y++) {
          for (var x = -2; x < 6; x++) {
            for (var j = 0; j < 2; j++) {
              final c = j > 0 ? lo : hi;
              (x + y).isOdd
                  ? t.rect(x * 17 + 1, y * 17 + 2 + j * 8, 15, 5.5, 2.5, c)
                  : t.rect(x * 17 + 2 + j * 8, y * 17 + 1, 5.5, 15, 2.5, c);
            }
          }
        }
      });
    case 'cardboard':
      shifted(13, 0, () {
        for (var j = -1; j < 8; j++) {
          t.rect(j * 13 + 1, 0, 6, 100, 0, lo);
          t.rect(j * 13 + 7, 0, 2, 100, 0, hi);
        }
      });
      for (var j = 0; j < 26; j++) {
        final x = n(3, 94), y = n(3, 94);
        t.circle(x, y, n(.6, .9), hi);
      }
    case 'denim':
      shifted(20, 0, () {
        for (var j = -2; j < 22; j++) {
          l(
            'M${j * 10 - 100} 0l100 100',
            j.isOdd ? lo : hi,
            j.isOdd ? 4.4 : 2.2,
          );
        }
      });
      l('M7 7H93M7 93H93', hi, 2, [5, 4]);
    case 'wool':
      shifted(15, 13, () {
        for (var x = -1; x < 7; x++) {
          for (var y = -1; y < 9; y++) {
            l('M${x * 15 + 1} ${y * 13 - 6}q1 9 6.5 12', hi, 5.6);
            l('M${x * 15 + 14} ${y * 13 - 6}q-1 9-6.5 12', lo, 5.6);
          }
        }
      });
    case 'walnut':
      for (var j = 0; j < 12; j++) {
        final y = j * 9.0 - 2;
        final a = n(y - 9, 6), b = n(y + 4, 6), c = n(y - 8, 5);
        own(
          Path()
            ..moveTo(-4, y)
            ..cubicTo(22, a, 40, b, 58, y)
            ..cubicTo(76, 2 * y - b, 88, c, 104, y + 2),
          j % 3 > 0 ? lo : hi,
          n(1, 3.4),
        );
      }
      // the knot, somewhere along the top or the foot, clear of the letter
      final kx = n(18, 64), ky = r() < .5 ? n(14, 8) : n(78, 8);
      t.fill(oval(kx, ky, 11, 6), lo);
      t.fill(oval(kx, ky, 4.5, 2), hi);
    case 'leather':
      for (var y = 0; y < 7; y++) {
        for (var x = 0; x < 7; x++) {
          final cx = x * 16 + (y % 2) * 8 + n(-2, 4), cy = y * 15 + n(3, 4);
          final rad = n(5.6, 2.4);
          t.fill(poly(ngon(cx, cy, rad, 7, r() * 3)), lo);
        }
      }
      shifted(3, 3, () => l('M6 30q10-8 24-5M70 82q14 1 24-9', hi, 2.2));
      l('M5 5H95V95H5Z', hi, 1.6, [4, 4]);
    case 'granite':
      for (var j = 0; j < 150; j++) {
        final x = n(1, 98), y = n(1, 98);
        t.circle(x, y, n(.8, 2.2), j % 3 == 0 ? hi : lo);
      }
    case 'marble':
      // some slabs are turned over, and each is cut at its own place
      if (r() < .5) {
        t.canvas.translate(100, 0);
        t.canvas.scale(-1, 1);
      }
      t.canvas.translate(n(-7, 14), n(-7, 14));
      l('M-14 20C-9 19 -7 21 -4 22C18 30 24 8 48 18S74 40 118 24', hi, 3.2);
      l('M34 14C38 34 20 46 24 62S14 88 -10 96', hi, 1.8);
      l('M116 62C86 58 84 78 66 78S46 98 32 112', lo, 4.6);
      l('M66 78C74 88 90 88 98 112', hi, 1.2);
    default:
      for (var j = 0; j < 42; j++) {
        final x = n(-20, 60), y = j * 2.4 + 1, w = n(30, 80);
        own(
          Path()
            ..moveTo(x, y)
            ..relativeLineTo(w, 0),
          j.isOdd ? hi : lo,
          max(.5, n(.5, 1)),
        );
      }
  }
}
