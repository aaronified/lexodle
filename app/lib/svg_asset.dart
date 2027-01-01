// The app's SVGs (icons, flags, the donate code) are compiled as the app is
// built: tools/asset_pack, the transformer named in pubspec.yaml, writes each
// as the vector_graphics binary that flutter_svg used to make from the XML
// when the picture was first shown, with the same settings. So the app draws
// the same pictures without carrying an XML parser and an SVG compiler.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Reads a compiled SVG from the assets. The bytes of one already read are
/// kept, as flutter_svg kept the ones it compiled: a picture shown again is
/// there without another trip to the asset bundle.
class CompiledSvgLoader extends BytesLoader {
  const CompiledSvgLoader(this.assetName);
  final String assetName;

  static final _read = <(AssetBundle, String), ByteData>{};

  AssetBundle _bundle(BuildContext? context) =>
      context != null ? DefaultAssetBundle.of(context) : rootBundle;

  @override
  Future<ByteData> loadBytes(BuildContext? context) async {
    final bundle = _bundle(context);
    final hit = _read[(bundle, assetName)];
    if (hit != null) return hit;
    // (a failure is not kept, and is the picture's to show, as it was)
    final data = await bundle.load(assetName);
    _read[(bundle, assetName)] = data;
    return data;
  }

  @override
  Object cacheKey(BuildContext? context) => (_bundle(context), assetName);

  @override
  bool operator ==(Object other) =>
      other is CompiledSvgLoader && other.assetName == assetName;

  @override
  int get hashCode => assetName.hashCode;

  @override
  String toString() => 'CompiledSvgLoader($assetName)';
}

/// The picture of the SVG asset [assetName], as SvgPicture.asset drew it.
SvgPicture svgAsset(
  String assetName, {
  double? width,
  double? height,
  ColorFilter? colorFilter,
  String? semanticsLabel,
}) => SvgPicture(
  CompiledSvgLoader(assetName),
  width: width,
  height: height,
  colorFilter: colorFilter,
  semanticsLabel: semanticsLabel,
);
