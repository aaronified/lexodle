// An SVG compiled to the vector_graphics binary form, with the settings
// flutter_svg's own loader compiles with when it reads an SVG in the app (its
// default theme, no optimizers), so the picture is the same one.
import 'dart:typed_data';

import 'package:vector_graphics_compiler/vector_graphics_compiler.dart';

Uint8List compileSvg(String xml) => encodeSvg(
  xml: xml,
  debugName: 'Svg loader',
  enableClippingOptimizer: false,
  enableMaskingOptimizer: false,
  enableOverdrawOptimizer: false,
);
