import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/tiles/still.dart';

/// What the graphics chip is given in one frame: everything on the screen is
/// drawn again in a frame in which anything moves.
class SceneCost {
  /// Paths, and pictures of strokes (a tile that is not an image yet).
  int paths = 0;

  /// What is blurred: shadows of boxes and of letters, and what lies behind a
  /// see-through sheet.
  int blurs = 0;

  /// Layers of their own (see-through or recoloured groups).
  int layers = 0;

  /// All the drawing calls.
  int calls = 0;

  void most(SceneCost o) {
    if (o.paths > paths) paths = o.paths;
    if (o.blurs > blurs) blurs = o.blurs;
    if (o.layers > layers) layers = o.layers;
    if (o.calls > calls) calls = o.calls;
  }

  @override
  String toString() =>
      'paths $paths, blurs $blurs, layers $layers, calls $calls';

  /// What the whole screen draws now, or what is under [of].
  static SceneCost now([Finder? of]) {
    final cost = SceneCost();
    final root = of == null
        ? RendererBinding.instance.renderViews.first.child!
        : of.evaluate().first.renderObject!;
    final context = _Context(_Counter(cost), cost);
    root.paint(context, Offset.zero);
    context.dispose();
    return cost;
  }
}

class _Counter implements Canvas {
  _Counter(this.cost);
  final SceneCost cost;
  var _saves = 1;

  @override
  void save() => _saves++;
  @override
  void saveLayer(Rect? bounds, Paint paint) {
    _saves++;
    cost.layers++;
  }

  @override
  void restore() => _saves--;
  @override
  int getSaveCount() => _saves;
  @override
  void restoreToCount(int count) => _saves = count;

  @override
  Object? noSuchMethod(Invocation i) {
    final name = '${i.memberName}';
    if (!name.contains('draw')) return null;
    cost.calls++;
    if (i.memberName == #drawPath || i.memberName == #drawPicture) {
      cost.paths++;
    }
    for (final a in i.positionalArguments) {
      if (a is Paint && a.maskFilter != null) cost.blurs++;
    }
    return null;
  }
}

class _Context extends TestRecordingPaintingContext {
  _Context(super.canvas, this.cost);
  final SceneCost cost;

  @override
  void paintChild(RenderObject child, Offset offset) {
    if (child is RenderParagraph) {
      child.text.visitChildren((span) {
        cost.blurs += [...?span.style?.shadows]
            .where((s) => s.blurRadius > 0)
            .length;
        return true;
      });
    }
    super.paintChild(child, offset);
  }

  @override
  void pushLayer(
    Layer childLayer,
    PaintingContextCallback painter,
    Offset offset, {
    Rect? childPaintBounds,
  }) {
    if (childLayer is BackdropFilterLayer) cost.blurs++;
    if (childLayer is OpacityLayer || childLayer is ShaderMaskLayer) {
      cost.layers++;
    }
    super.pushLayer(
      childLayer,
      painter,
      offset,
      childPaintBounds: childPaintBounds,
    );
  }

  @override
  ColorFilterLayer pushColorFilter(
    Offset offset,
    ColorFilter colorFilter,
    PaintingContextCallback painter, {
    ColorFilterLayer? oldLayer,
  }) {
    cost.layers++;
    painter(this, offset);
    return ColorFilterLayer();
  }
}

/// Runs [frames] frames of 16 ms, each with the images asked for in it made
/// before the next, and gives the most that one of them draws.
Future<SceneCost> mostOf(WidgetTester t, int frames, [Finder? of]) async {
  final most = SceneCost();
  for (var i = 0; i < frames; i++) {
    await t.pump(const Duration(milliseconds: 16));
    most.most(SceneCost.now(of));
    if (StillTiles.images) {
      await t.runAsync(() async {
        // (materials come by themselves)
        await Future<void>.delayed(const Duration(milliseconds: 4));
        for (var n = 0; n < 500 && StillTiles.instance.making > 0; n++) {
          await Future<void>.delayed(const Duration(milliseconds: 2));
        }
      });
    }
  }
  return most;
}
