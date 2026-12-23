// Hallmark · redesign: full · scope: app screens · genre: playful · theme: Hum (by request) · v2.0.0
// pre-emit critique: P4 H4 E4 S4 R4 V3 · weakest: V, the information architecture stays the owner's,
// so variety comes from Hum's material: a pear field for the lead figure, ledger sheets for lists,
// card-stock controls and torn paper seams; no second accent gradient, no icons in coin tiles.
// floor: Flutter/Dart has no CSS render tier; Floor checked by inspection, flutter analyze and 390x844 widget tests.
// to-verify: Chillax TTF bundled locally (Fontshare, free license); real phone capture still pending an Android device.

/// Card-stock colours a group mark can wear; all keep ink contrast above 7:1.
/// App chrome colours live in `HumPalette` (see `hum_palette.dart`).
const List<int> groupColorChoices = [
  0xFFF7D21A, // pear
  0xFFC6DFEF, // sugar
  0xFFD4F1D8, // mint soft
  0xFFEFD4A3, // sand light
  0xFFE6E1D1, // paper 3
  0xFFFCFBF6, // card
];

const List<String> _groupStockNames = [
  'pear',
  'sugar',
  'mint',
  'sand',
  'oat',
  'card',
];

/// Resolve a stored group swatch to one of Hum's paper stocks. Older colour
/// values collapse to a deterministic stock by name so no rainbow survives.
int humGroupStock(String name, int? storedColor) {
  if (storedColor != null && groupColorChoices.contains(storedColor)) {
    return storedColor;
  }
  if (storedColor == null) {
    final hash = name.runes.fold<int>(7, (a, b) => (a * 31 + b) & 0x7fffffff);
    return groupColorChoices[hash % groupColorChoices.length];
  }
  // Legacy green/orange/blue/purple values map near their closest paper stock.
  const legacyToStock = <int, int>{
    0xFFE07A5F: 0xFFC6DFEF,
    0xFF3D8D7A: 0xFFD4F1D8,
    0xFF5B7DB1: 0xFFC6DFEF,
    0xFFB07AA1: 0xFFEFD4A3,
    0xFFD49B3C: 0xFFEFD4A3,
    0xFF7A8471: 0xFFE6E1D1,
    0xFF2F6B4F: 0xFFD4F1D8,
    0xFFC25B6E: 0xFFEFD4A3,
  };
  return legacyToStock[storedColor] ?? 0xFFFCFBF6;
}

String humGroupStockName(int colorValue) {
  final index = groupColorChoices.indexOf(colorValue);
  return index < 0 ? _groupStockNames.last : _groupStockNames[index];
}
