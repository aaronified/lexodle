/// The kind of colour vision the tiles and keys are coloured for. Stored by
/// name, so the names must not change.
enum ColourVision {
  off,
  deuteranopia,
  protanopia,
  tritanopia,
  monochromacy;

  static ColourVision? named(String? name) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    return null;
  }
}
