// Hallmark · redesign: full · scope: app screens · genre: playful · theme: Hum (by request) · v2.0.0
// pre-emit critique: P4 H4 E4 S4 R4 V3 · weakest: V, the information architecture stays the owner's,
// so variety comes from Hum's material: a pear field for the lead figure, ledger sheets for lists,
// card-stock controls and torn paper seams; no second accent gradient, no icons in coin tiles.
// floor: Flutter/Dart has no CSS render tier; Floor checked by inspection, flutter analyze and 390x844 widget tests.
// to-verify: Chillax TTF bundled locally (Fontshare, free license); real phone capture still pending an Android device.

import 'package:flutter/material.dart';

/// Hum's tokens live here and nowhere else. Screens reference roles, never
/// literal colours, so a palette change stays a one-file edit.
class AppColors {
  const AppColors._();

  // Paper, cards and ink
  static const Color paper = Color(0xFFF7F5EC);
  static const Color paper2 = Color(0xFFF0EDE0);
  static const Color paper3 = Color(0xFFE6E1D1);
  static const Color card = Color(0xFFFCFBF6);
  static const Color fringe = Color(0xFFFEFCF8);
  static const Color edge = Color(0xFFD2C6AA);
  static const Color rule = Color(0xFFD7D4C9);
  static const Color ink = Color(0xFF12161C);
  static const Color ink2 = Color(0xFF272C32);
  static const Color muted = Color(0xFF565B63);
  static const Color transparent = Color(0x00000000);

  // Three accents with separate jobs, plus craft stock for paper labels
  static const Color pear = Color(0xFFF7D21A);
  static const Color pearDeep = Color(0xFFC9A000);
  static const Color blue = Color(0xFF0064BE);
  static const Color focus = Color(0xFF0064BE);
  static const Color coral = Color(0xFFFF5E63);
  static const Color mint = Color(0xFF70E093);
  static const Color mintDeep = Color(0xFF00713E);
  static const Color mintSoft = Color(0xFFD4F1D8);
  static const Color sugar = Color(0xFFC6DFEF);
  static const Color hill1 = Color(0xFFEBF0DA);
  static const Color hill2 = Color(0xFFD6EACC);
  static const Color leaf = Color(0xFF36A558);
  static const Color kraft = Color(0xFFAE7D52);
  static const Color sand = Color(0xFFD9AC69);
  static const Color sandSoft = Color(0xFFF6E6CB);
  static const Color sandLight = Color(0xFFEFD4A3);
  static const Color amberInk = Color(0xFF6E461A);
  static const Color danger = Color(0xFFAC1922);
  static const Color dangerSoft = Color(0xFFFFDFDC);

  // Role aliases used by the app's existing widgets: ink carries emphasis,
  // mint carries growth, blue carries links and focus, coral stays one moment.
  static const Color background = paper;
  static const Color surface = card;
  static const Color surfaceAlt = paper2;
  static const Color border = rule;
  static const Color borderStrong = edge;
  static const Color primary = ink;
  static const Color primaryDark = ink;
  static const Color accent = pear;
  static const Color accentDeep = pearDeep;
  static const Color accentSoft = sandSoft;
  static const Color accentBlue = blue;
  static const Color blueSoft = sugar;
  static const Color warning = amberInk;
  static const Color warningSoft = sandSoft;
  static const Color success = mintDeep;
  static const Color successSoft = mintSoft;

  // Legacy role names folded into Hum's palette for in-flight screens.
  static const Color purple = kraft;
  static const Color purpleSoft = sandSoft;

  static const Color groupFallback = card;
}

/// Card-stock colours a group mark can wear; all keep ink contrast above 7:1.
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
