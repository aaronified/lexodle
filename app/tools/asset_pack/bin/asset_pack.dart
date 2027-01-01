// The asset transformer named in pubspec.yaml; Flutter runs it for each file
// of a transformed folder as the app (or a test's asset bundle) is built:
//   dart run asset_pack --input=<file> --output=<file> words
// "words" packs a .txt word list; any other file of the folder is copied as
// it is.
import 'dart:io';

import 'package:asset_pack/words.dart';

void main(List<String> args) {
  String? input, output, kind;
  for (final a in args) {
    if (a.startsWith('--input=')) {
      input = a.substring(8);
    } else if (a.startsWith('--output=')) {
      output = a.substring(9);
    } else {
      kind = a;
    }
  }
  if (input == null || output == null || kind == null) {
    stderr.writeln('usage: asset_pack --input=<file> --output=<file> words');
    exitCode = 64;
    return;
  }
  try {
    final from = File(input);
    if (kind == 'words' && input.endsWith('.txt')) {
      File(output).writeAsStringSync(packWordList(from.readAsStringSync()));
    } else if (kind == 'words') {
      from.copySync(output);
    } else {
      stderr.writeln('asset_pack: no such kind: $kind');
      exitCode = 64;
    }
  } catch (e) {
    stderr.writeln('asset_pack: could not transform $input: $e');
    exitCode = 1;
  }
}
