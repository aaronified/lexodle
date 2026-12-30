/// The names of the tile styles, textures and fonts, as they are stored. Pure
/// Dart, so the store and the backup can check them. The names must not change:
/// they are kept in preferences and backups and make up asset file names.
library;

/// The styles by number: 0 is plain, then 1 to 28.
const tileStyleNames = <String>[
  'plain', 'bandhani', 'kantha stitch', 'athangudi', 'kolam', 'shisha', //
  'jali screen', 'block print', 'riso halftone', 'wax seal', 'cut gems',
  'origami', 'split flap', 'scratch card', 'chatai weave', 'patang kite',
  'diya', 'filling jar', 'contour map', 'punched ticket', 'mosaic',
  'button cushion', 'pillow', 'heart', 'flower', 'honey hexagon', 'cloud',
  'dewdrop', 'plump star',
];

const noTexture = 'none';

/// The textures of the plain tile.
const tileTextureNames = <String>[
  noTexture, 'cotton', 'linen', 'canvas', 'cardboard', 'denim', 'wool', //
  'walnut', 'leather', 'granite', 'marble', 'brushed metal',
];

/// The family every other font falls back to, last, for a glyph it lacks.
const monoFont = 'JetBrainsMono';

/// The family asked before [monoFont] for a glyph a font lacks: Fira Sans, whose
/// Cyrillic is drawn as text, not in letters of one width.
const cyrillicFallback = 'TileFira';

/// The fonts by stored id: the font family, the name shown and the size it is
/// drawn at. A font is the whole app's: tiles, keys and text (see LexodleApp).
const tileFonts = <String, ({String family, String name, double scale})>{
  'jetbrains': (family: monoFont, name: 'JetBrains Mono', scale: 1),
  'atkinson': (
    family: 'TileAtkinson',
    name: 'Atkinson Hyperlegible Next',
    scale: 1,
  ),
  'libron': (family: 'TileLibron', name: 'Libron', scale: 1),
  'merienda': (family: 'TileMerienda', name: 'Merienda', scale: .86),
  'nunito': (family: 'TileNunito', name: 'Nunito', scale: 1),
  'bitter': (family: 'TileBitter', name: 'Bitter', scale: 1),
  'fira': (family: 'TileFira', name: 'Fira Sans', scale: 1),
};

const defaultTileFont = 'libron';
