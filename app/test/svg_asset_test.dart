// The SVGs are compiled as the app is built (tools/asset_pack, named in
// pubspec.yaml). What is bundled for each must be the very bytes flutter_svg
// made from the .svg file when it read one in the app: its own compiler with
// its own settings, so the picture drawn is the same.
import 'dart:io';

import 'package:asset_pack/svg.dart' as tool;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/svg_asset.dart';

List<File> _svgs() => [
  for (final dir in ['assets/icons', 'assets/flags', 'assets/donate'])
    ...Directory(dir)
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.svg')),
]..sort((a, b) => a.path.compareTo(b.path));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'every bundled svg is what flutter_svg compiled from its file',
    () async {
      final files = _svgs();
      expect(files.length, greaterThan(100));
      for (final f in files) {
        final key = f.path.replaceAll(r'\', '/');
        final xml = f.readAsStringSync();
        // what SvgPicture.asset made of the file: flutter_svg's own loader
        final made = await SvgStringLoader(xml).loadBytes(null);
        final want = made.buffer.asUint8List(
          made.offsetInBytes,
          made.lengthInBytes,
        );
        expect(tool.compileSvg(xml), want, reason: key);
        final bundled = await rootBundle.load(key);
        expect(
          bundled.buffer.asUint8List(
            bundled.offsetInBytes,
            bundled.lengthInBytes,
          ),
          want,
          reason: '$key: the bundle is not compiled',
        );
      }
    },
  );

  test('the other files of those folders are bundled as they are', () async {
    for (final name in [
      'assets/icons/LICENSE-tabler.txt',
      'assets/flags/NOTICE.txt',
    ]) {
      expect(await rootBundle.loadString(name), File(name).readAsStringSync());
    }
  });

  testWidgets('a picture is drawn from the compiled asset, and read once', (
    tester,
  ) async {
    const loader = CompiledSvgLoader('assets/icons/lock.svg');
    expect(loader, const CompiledSvgLoader('assets/icons/lock.svg'));
    expect(loader, isNot(const CompiledSvgLoader('assets/icons/target.svg')));
    final first = await tester.runAsync(() => loader.loadBytes(null));
    final again = await tester.runAsync(() => loader.loadBytes(null));
    expect(identical(first, again), isTrue);

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: svgAsset(
            'assets/icons/lock.svg',
            width: 24,
            height: 24,
            colorFilter: const ColorFilter.mode(Colors.pink, BlendMode.srcIn),
            semanticsLabel: 'lock',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final picture = tester.widget<SvgPicture>(find.byType(SvgPicture));
    expect(picture.bytesLoader, loader);
    expect(picture.width, 24);
    expect(picture.height, 24);
    expect(picture.fit, BoxFit.contain);
    expect(picture.semanticsLabel, 'lock');
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(SvgPicture)), const Size(24, 24));
  });

  test('an asset that is not there fails, and is asked for again', () async {
    const missing = CompiledSvgLoader('assets/icons/no-such-icon.svg');
    await expectLater(missing.loadBytes(null), throwsA(anything));
    await expectLater(missing.loadBytes(null), throwsA(anything));
  });
}
