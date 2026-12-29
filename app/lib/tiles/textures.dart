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

  final _shaders = <String, ui.Shader?>{};

  /// Side [side] (0 light, 1 dark) of [name], one image to the 100 unit box;
  /// null while it loads or when it cannot.
  ui.Shader? shader(String name, int side) {
    final key = '${name}_${side == 0 ? 'light' : 'dark'}';
    if (!_shaders.containsKey(key)) {
      _shaders[key] = null;
      unawaited(_load(key));
    }
    return _shaders[key];
  }

  Future<void> _load(String key) async {
    try {
      final data = await rootBundle.load('assets/tiles/textures/$key.png');
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      final image = (await codec.getNextFrame()).image;
      _shaders[key] = ui.ImageShader(
        image,
        TileMode.repeated,
        TileMode.repeated,
        Matrix4.diagonal3Values(
          100 / image.width,
          100 / image.height,
          1,
        ).storage,
        filterQuality: FilterQuality.medium,
      );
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
  const white = tileLight, black = tileShadow;
  final (side, a, b) = f.blank
      ? (p.dark ? (0, .085, .2) : (1, .11, .3))
      : grain(f);
  final Color hi, lo;
  if (f.blank) {
    hi = mix(base, p.dark ? white : black, p.dark ? .11 : .07);
    lo = mix(base, black, p.dark ? .45 : .16);
  } else {
    hi = mix(base, white, (side == 0 ? a : b) * .62);
    lo = mix(base, black, (side == 0 ? b : a) * .62);
  }
  t.fill(shape, base, raw: true);
  if (f.blank) t.line(shape, p.faint, f.edgeWidth);
  if (spec == null) return;
  t.clip(shape, () {
    _weave(t, name, hi, lo);
    t.over(rrect(0, 0, 100, 100), spec.$1, side, a * .45);
    t.over(rrect(0, 0, 100, 100), spec.$1, 1 - side, b * .45);
  });
  if (spec.$2) {
    t.line(
      svg('M6 32V14Q6 6 14 6H42'),
      mix(base, white, f.x && p.dark ? .14 : (p.dark && f.blank ? .16 : .6)),
      3.2,
      opacity: .8,
    );
  }
}

/// Each material's own build, in the two tones the letter's contrast allows.
void _weave(TileCanvas t, String name, Color hi, Color lo) {
  final r = rnd(name.length * 97 + name.codeUnitAt(0));
  double n(num v, [num m = 1]) => v + r() * m;
  void l(String d, Color c, double w, [List<double>? dash]) =>
      t.line(svg(d), c, w, dash: dash);
  switch (name) {
    case 'cotton':
      for (var y = 0; y < 12; y++) {
        for (var x = 0; x < 12; x++) {
          t.circle(
            x * 8.6 + 2 + (y % 2) * 4.3,
            y * 8.6 + 3,
            1.7,
            (x + y).isOdd ? hi : lo,
          );
        }
      }
    case 'linen':
      for (var j = 0; j < 16; j++) {
        l('M0 ${n(j * 6.4, 2)}H100', j % 3 > 0 ? hi : lo, n(.6, 2));
      }
      for (var j = 0; j < 9; j++) {
        l('M${n(j * 11.5, 3)} 0V100', j.isOdd ? lo : hi, n(.5, 1.4));
      }
      for (var j = 0; j < 9; j++) {
        l('M${n(0, 80)} ${n(4, 92)}h${n(8, 14)}', lo, 3.4);
      }
    case 'canvas':
      for (var y = 0; y < 6; y++) {
        for (var x = 0; x < 6; x++) {
          for (var j = 0; j < 2; j++) {
            final c = j > 0 ? lo : hi;
            (x + y).isOdd
                ? t.rect(x * 17 + 1, y * 17 + 2 + j * 8, 15, 5.5, 2.5, c)
                : t.rect(x * 17 + 2 + j * 8, y * 17 + 1, 5.5, 15, 2.5, c);
          }
        }
      }
    case 'cardboard':
      for (var j = 0; j < 8; j++) {
        t.rect(j * 13 + 1, 0, 6, 100, 0, lo);
        t.rect(j * 13 + 7, 0, 2, 100, 0, hi);
      }
      for (var j = 0; j < 26; j++) {
        final x = n(3, 94), y = n(3, 94);
        t.circle(x, y, n(.6, .9), hi);
      }
    case 'denim':
      for (var j = 0; j < 22; j++) {
        l('M${j * 10 - 100} 0l100 100', j.isOdd ? lo : hi, j.isOdd ? 4.4 : 2.2);
      }
      l('M7 7H93M7 93H93', hi, 2, [5, 4]);
    case 'wool':
      for (var x = 0; x < 7; x++) {
        for (var y = 0; y < 9; y++) {
          l('M${x * 15 + 1} ${y * 13 - 6}q1 9 6.5 12', hi, 5.6);
          l('M${x * 15 + 14} ${y * 13 - 6}q-1 9-6.5 12', lo, 5.6);
        }
      }
    case 'walnut':
      for (var j = 0; j < 12; j++) {
        final y = j * 9 - 2;
        final a = n(y - 9, 6), b = n(y + 4, 6), c = n(y - 8, 5);
        l(
          'M-4 ${y}C22 $a 40 $b 58 ${y}S88 $c 104 ${y + 2}',
          j % 3 > 0 ? lo : hi,
          n(1, 3.4),
        );
      }
      t.fill(oval(79, 21, 11, 6), lo);
      t.fill(oval(79, 21, 4.5, 2), hi);
    case 'leather':
      for (var y = 0; y < 7; y++) {
        for (var x = 0; x < 7; x++) {
          final cx = x * 16 + (y % 2) * 8 + n(-2, 4), cy = y * 15 + n(3, 4);
          final rad = n(5.6, 2.4);
          t.fill(poly(ngon(cx, cy, rad, 7, r() * 3)), lo);
        }
      }
      l('M6 30q10-8 24-5M70 82q14 1 24-9', hi, 2.2);
      l('M5 5H95V95H5Z', hi, 1.6, [4, 4]);
    case 'granite':
      for (var j = 0; j < 150; j++) {
        final x = n(1, 98), y = n(1, 98);
        t.circle(x, y, n(.8, 2.2), j % 3 == 0 ? hi : lo);
      }
    case 'marble':
      l('M-4 22C18 30 24 8 48 18S74 40 104 26', hi, 3.2);
      l('M34 14C38 34 20 46 24 62S14 88 2 92', hi, 1.8);
      l('M104 60C86 58 84 78 66 78S46 98 40 104', lo, 4.6);
      l('M66 78C74 88 90 88 96 104', hi, 1.2);
    default:
      for (var j = 0; j < 42; j++) {
        final x = n(-20, 60), w = n(30, 80);
        l('M$x ${j * 2.4 + 1}h$w', j.isOdd ? hi : lo, max(.5, n(.5, 1)));
      }
  }
}
