import 'package:flutter/widgets.dart';

/// Localized copy for the Appearance section in Settings and the Chat alias
/// shortcut.
class AppearanceStrings {
  final bool isId;

  const AppearanceStrings(this.isId);

  String get appearanceTitle => isId ? 'Tampilan' : 'Appearance';

  // Palette picker
  String get paletteSectionLabel => isId ? 'Palet warna' : 'Colour palette';

  String paletteName(String id) {
    return switch (id) {
      'hum_pear' => 'Hum Pear',
      'harbor_sky' => 'Harbor Sky',
      'matcha_oat' => 'Matcha Oat',
      'clay_paper' => 'Clay Paper',
      _ => 'Hum Pear',
    };
  }

  String paletteDescription(String id) {
    switch (id) {
      case 'hum_pear':
        return isId
            ? 'Kertas krem hangat dengan aksen pir.'
            : 'Warm cream paper with pear accents.';
      case 'harbor_sky':
        return isId
            ? 'Kertas sejuk dan tenang dengan aksen biru pelabuhan.'
            : 'Cool, calm paper with harbor blue accents.';
      case 'matcha_oat':
        return isId
            ? 'Hijau matcha lembut di atas kertas gandum.'
            : 'Soft matcha greens on oat paper.';
      case 'clay_paper':
        return isId
            ? 'Tanah liat hangat di atas kertas berpasir.'
            : 'Warm clay tones on sandy paper.';
      default:
        return isId
            ? 'Kertas krem hangat dengan aksen pir.'
            : 'Warm cream paper with pear accents.';
    }
  }

  // UI scale
  String get scaleSectionLabel => isId ? 'Ukuran tampilan' : 'Display size';
  String get scaleAuto => isId ? 'Otomatis' : 'Auto';
  String get scaleSmall => isId ? 'Kecil' : 'Small';
  String get scaleNormal => 'Normal';
  String get scaleLarge => isId ? 'Besar' : 'Large';
  String get scaleExtraLarge => isId ? 'Ekstra besar' : 'Extra large';

  String scaleAutoSummary(double scale) {
    final percent = (scale * 100).round();
    return isId ? 'Mengikuti layar · $percent%' : 'Follows screen · $percent%';
  }

  String scaleManualSummary(double scale) {
    final percent = (scale * 100).round();
    return isId ? 'Manual · $percent%' : 'Manual · $percent%';
  }

  String get scaleNote => isId
      ? 'Otomatis mengikuti ukuran layar. Skala manual tersedia dari 85% hingga 120%.'
      : 'Auto follows your screen size. Manual scale ranges from 85% to 120%.';

  // Chat aliases
  String get chatSectionTitle => 'Chat';
  String get chatAliasesTitle => isId ? 'Alias chat' : 'Chat aliases';
  String get chatAliasesSubtitle => isId
      ? 'Atur alias grup dan orang untuk chat'
      : 'Manage group and people aliases for chat';

  // Errors
  String get appearanceSaveFailed => isId
      ? 'Gagal menyimpan tampilan. Coba lagi.'
      : 'Could not save appearance. Try again.';
}

extension AppearanceStringsContext on BuildContext {
  AppearanceStrings get apS =>
      AppearanceStrings(Localizations.localeOf(this).languageCode == 'id');
}
