/// Every tile style there is code for, by number.
library;

import 'style.dart';
import 'styles_a.dart';
import 'styles_b.dart';
import 'styles_c.dart';

final Map<int, TileStyle> tileStyles = {
  for (final s in [...stylesA, ...stylesB, ...stylesC]) s.number: s,
};
