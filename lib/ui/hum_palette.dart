import 'package:flutter/material.dart';

import '../domain/appearance.dart' show appearancePaletteIds;

/// Runtime Hum colour roles, delivered as a [ThemeExtension] so the whole app
/// can switch paper palettes without touching static token references.
///
/// Field names mirror the legacy `AppColors` roles (plus alias getters for the
/// older semantic names), so migrating a widget is mechanical:
/// `AppColors.foo` -> `palette.foo` or `context.hum.foo`.
@immutable
class HumPalette extends ThemeExtension<HumPalette> {
  // Paper, cards and ink
  final Color paper;
  final Color paper2;
  final Color paper3;
  final Color card;
  final Color fringe;
  final Color edge;
  final Color rule;
  final Color ink;
  final Color ink2;
  final Color muted;

  // Three accents with separate jobs, plus craft stock for paper labels
  final Color pear;
  final Color pearDeep;
  final Color blue;
  final Color focus;
  final Color coral;
  final Color mint;
  final Color mintDeep;
  final Color mintSoft;
  final Color sugar;
  final Color hill1;
  final Color hill2;
  final Color leaf;
  final Color kraft;
  final Color sand;
  final Color sandSoft;
  final Color sandLight;
  final Color amberInk;
  final Color danger;
  final Color dangerSoft;

  const HumPalette({
    required this.paper,
    required this.paper2,
    required this.paper3,
    required this.card,
    required this.fringe,
    required this.edge,
    required this.rule,
    required this.ink,
    required this.ink2,
    required this.muted,
    required this.pear,
    required this.pearDeep,
    required this.blue,
    required this.focus,
    required this.coral,
    required this.mint,
    required this.mintDeep,
    required this.mintSoft,
    required this.sugar,
    required this.hill1,
    required this.hill2,
    required this.leaf,
    required this.kraft,
    required this.sand,
    required this.sandSoft,
    required this.sandLight,
    required this.amberInk,
    required this.danger,
    required this.dangerSoft,
  });

  // Legacy semantic aliases used by theme/UI code.
  Color get background => paper;
  Color get surface => card;
  Color get surfaceAlt => paper2;
  Color get border => rule;
  Color get borderStrong => edge;
  Color get primary => ink;
  Color get primaryDark => ink;
  Color get accent => pear;
  Color get accentDeep => pearDeep;
  Color get accentSoft => sandSoft;
  Color get accentBlue => blue;
  Color get blueSoft => sugar;
  Color get warning => amberInk;
  Color get warningSoft => sandSoft;
  Color get success => mintDeep;
  Color get successSoft => mintSoft;
  Color get purple => kraft;
  Color get purpleSoft => sandSoft;
  Color get groupFallback => card;
  Color get transparent => const Color(0x00000000);
  Color get onPrimary => ink;

  /// Resolves the active palette from the ambient theme, falling back to the
  /// default Hum pear palette when no extension is registered.
  static HumPalette of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<HumPalette>() ?? HumPalettes.pear;
  }

  @override
  HumPalette copyWith({
    Color? paper,
    Color? paper2,
    Color? paper3,
    Color? card,
    Color? fringe,
    Color? edge,
    Color? rule,
    Color? ink,
    Color? ink2,
    Color? muted,
    Color? pear,
    Color? pearDeep,
    Color? blue,
    Color? focus,
    Color? coral,
    Color? mint,
    Color? mintDeep,
    Color? mintSoft,
    Color? sugar,
    Color? hill1,
    Color? hill2,
    Color? leaf,
    Color? kraft,
    Color? sand,
    Color? sandSoft,
    Color? sandLight,
    Color? amberInk,
    Color? danger,
    Color? dangerSoft,
  }) {
    return HumPalette(
      paper: paper ?? this.paper,
      paper2: paper2 ?? this.paper2,
      paper3: paper3 ?? this.paper3,
      card: card ?? this.card,
      fringe: fringe ?? this.fringe,
      edge: edge ?? this.edge,
      rule: rule ?? this.rule,
      ink: ink ?? this.ink,
      ink2: ink2 ?? this.ink2,
      muted: muted ?? this.muted,
      pear: pear ?? this.pear,
      pearDeep: pearDeep ?? this.pearDeep,
      blue: blue ?? this.blue,
      focus: focus ?? this.focus,
      coral: coral ?? this.coral,
      mint: mint ?? this.mint,
      mintDeep: mintDeep ?? this.mintDeep,
      mintSoft: mintSoft ?? this.mintSoft,
      sugar: sugar ?? this.sugar,
      hill1: hill1 ?? this.hill1,
      hill2: hill2 ?? this.hill2,
      leaf: leaf ?? this.leaf,
      kraft: kraft ?? this.kraft,
      sand: sand ?? this.sand,
      sandSoft: sandSoft ?? this.sandSoft,
      sandLight: sandLight ?? this.sandLight,
      amberInk: amberInk ?? this.amberInk,
      danger: danger ?? this.danger,
      dangerSoft: dangerSoft ?? this.dangerSoft,
    );
  }

  @override
  HumPalette lerp(covariant ThemeExtension<HumPalette>? other, double t) {
    if (other is! HumPalette) return this;
    if (t <= 0) return this;
    if (t >= 1) return other;
    return HumPalette(
      paper: Color.lerp(paper, other.paper, t)!,
      paper2: Color.lerp(paper2, other.paper2, t)!,
      paper3: Color.lerp(paper3, other.paper3, t)!,
      card: Color.lerp(card, other.card, t)!,
      fringe: Color.lerp(fringe, other.fringe, t)!,
      edge: Color.lerp(edge, other.edge, t)!,
      rule: Color.lerp(rule, other.rule, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      ink2: Color.lerp(ink2, other.ink2, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      pear: Color.lerp(pear, other.pear, t)!,
      pearDeep: Color.lerp(pearDeep, other.pearDeep, t)!,
      blue: Color.lerp(blue, other.blue, t)!,
      focus: Color.lerp(focus, other.focus, t)!,
      coral: Color.lerp(coral, other.coral, t)!,
      mint: Color.lerp(mint, other.mint, t)!,
      mintDeep: Color.lerp(mintDeep, other.mintDeep, t)!,
      mintSoft: Color.lerp(mintSoft, other.mintSoft, t)!,
      sugar: Color.lerp(sugar, other.sugar, t)!,
      hill1: Color.lerp(hill1, other.hill1, t)!,
      hill2: Color.lerp(hill2, other.hill2, t)!,
      leaf: Color.lerp(leaf, other.leaf, t)!,
      kraft: Color.lerp(kraft, other.kraft, t)!,
      sand: Color.lerp(sand, other.sand, t)!,
      sandSoft: Color.lerp(sandSoft, other.sandSoft, t)!,
      sandLight: Color.lerp(sandLight, other.sandLight, t)!,
      amberInk: Color.lerp(amberInk, other.amberInk, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      dangerSoft: Color.lerp(dangerSoft, other.dangerSoft, t)!,
    );
  }
}

extension HumPaletteContext on BuildContext {
  HumPalette get hum => HumPalette.of(this);
}

/// Named light, warm-paper palettes available to the app.
class HumPalettes {
  const HumPalettes._();

  /// Current Hum palette (formerly `AppColors`).
  static const HumPalette pear = HumPalette(
    paper: Color(0xFFF7F5EC),
    paper2: Color(0xFFF0EDE0),
    paper3: Color(0xFFE6E1D1),
    card: Color(0xFFFCFBF6),
    fringe: Color(0xFFFEFCF8),
    edge: Color(0xFFD2C6AA),
    rule: Color(0xFFD7D4C9),
    ink: Color(0xFF12161C),
    ink2: Color(0xFF272C32),
    muted: Color(0xFF565B63),
    pear: Color(0xFFF7D21A),
    pearDeep: Color(0xFFC9A000),
    blue: Color(0xFF005A9C),
    focus: Color(0xFF005A9C),
    coral: Color(0xFFFF5E63),
    mint: Color(0xFF70E093),
    mintDeep: Color(0xFF00713E),
    mintSoft: Color(0xFFD4F1D8),
    sugar: Color(0xFFC6DFEF),
    hill1: Color(0xFFEBF0DA),
    hill2: Color(0xFFD6EACC),
    leaf: Color(0xFF36A558),
    kraft: Color(0xFFAE7D52),
    sand: Color(0xFFD9AC69),
    sandSoft: Color(0xFFF6E6CB),
    sandLight: Color(0xFFEFD4A3),
    amberInk: Color(0xFF6E461A),
    danger: Color(0xFFAC1922),
    dangerSoft: Color(0xFFFFDFDC),
  );

  static const HumPalette sky = HumPalette(
    paper: Color(0xFFF4F6F2),
    paper2: Color(0xFFEAEFE9),
    paper3: Color(0xFFDDE6DD),
    card: Color(0xFFFBFCF8),
    fringe: Color(0xFFFDFEFB),
    edge: Color(0xFFBFCBC2),
    rule: Color(0xFFCED8CE),
    ink: Color(0xFF111820),
    ink2: Color(0xFF27323B),
    muted: Color(0xFF56636B),
    pear: Color(0xFFB9D7EA),
    pearDeep: Color(0xFF356E8C),
    blue: Color(0xFF145A7A),
    focus: Color(0xFF145A7A),
    coral: Color(0xFFE0715B),
    mint: Color(0xFFA9D8BE),
    mintDeep: Color(0xFF17624A),
    mintSoft: Color(0xFFD8EDE1),
    sugar: Color(0xFFD6E8F2),
    hill1: Color(0xFFE4EEE5),
    hill2: Color(0xFFD2E4D8),
    leaf: Color(0xFF2F8A62),
    kraft: Color(0xFFA6825E),
    sand: Color(0xFFD6B58A),
    sandSoft: Color(0xFFF0E6D5),
    sandLight: Color(0xFFE4D2B6),
    amberInk: Color(0xFF69491F),
    danger: Color(0xFFA62029),
    dangerSoft: Color(0xFFFBDFDD),
  );

  static const HumPalette matcha = HumPalette(
    paper: Color(0xFFF5F4E9),
    paper2: Color(0xFFECEBDB),
    paper3: Color(0xFFE1E0CC),
    card: Color(0xFFFCFCF5),
    fringe: Color(0xFFFEFEF9),
    edge: Color(0xFFC8C7AF),
    rule: Color(0xFFD6D5C0),
    ink: Color(0xFF131810),
    ink2: Color(0xFF293026),
    muted: Color(0xFF5C6557),
    pear: Color(0xFFC9D9A8),
    pearDeep: Color(0xFF58723D),
    blue: Color(0xFF1F5F6E),
    focus: Color(0xFF1F5F6E),
    coral: Color(0xFFDD7A5D),
    mint: Color(0xFFACD8BD),
    mintDeep: Color(0xFF2E6B4F),
    mintSoft: Color(0xFFD9ECDF),
    sugar: Color(0xFFD7EAE8),
    hill1: Color(0xFFE8EDD9),
    hill2: Color(0xFFD8E3C5),
    leaf: Color(0xFF3D8A5C),
    kraft: Color(0xFFA57D55),
    sand: Color(0xFFD8B989),
    sandSoft: Color(0xFFF1E8D4),
    sandLight: Color(0xFFE6D7B9),
    amberInk: Color(0xFF694A1F),
    danger: Color(0xFFA42729),
    dangerSoft: Color(0xFFFADDD8),
  );

  static const HumPalette clay = HumPalette(
    paper: Color(0xFFF8F3EA),
    paper2: Color(0xFFF0E8DA),
    paper3: Color(0xFFE7DBC8),
    card: Color(0xFFFDFAF4),
    fringe: Color(0xFFFFFCF7),
    edge: Color(0xFFD2BFA8),
    rule: Color(0xFFDDCFBD),
    ink: Color(0xFF1A1512),
    ink2: Color(0xFF30261F),
    muted: Color(0xFF665B52),
    pear: Color(0xFFEFC7A8),
    pearDeep: Color(0xFF9A5638),
    blue: Color(0xFF205B7A),
    focus: Color(0xFF205B7A),
    coral: Color(0xFFD9684F),
    mint: Color(0xFFACD6BC),
    mintDeep: Color(0xFF2E6B4F),
    mintSoft: Color(0xFFD9EADD),
    sugar: Color(0xFFD6E6EE),
    hill1: Color(0xFFECEDDB),
    hill2: Color(0xFFDFE2C9),
    leaf: Color(0xFF4A845C),
    kraft: Color(0xFFA9784C),
    sand: Color(0xFFD7AD78),
    sandSoft: Color(0xFFF3E5D3),
    sandLight: Color(0xFFE8D2B5),
    amberInk: Color(0xFF684A20),
    danger: Color(0xFFA42729),
    dangerSoft: Color(0xFFFADDD8),
  );

  static const List<String> ids = appearancePaletteIds;

  static const Map<String, HumPalette> values = {
    'hum_pear': pear,
    'harbor_sky': sky,
    'matcha_oat': matcha,
    'clay_paper': clay,
  };

  static HumPalette byId(String? id) => values[id] ?? pear;
}
