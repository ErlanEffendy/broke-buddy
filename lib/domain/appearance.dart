import 'dart:math' as math;
import 'dart:ui' show Size;

/// Settings keys used to persist the user's appearance choices.
const String appearanceThemePaletteKey = 'theme_palette';
const String appearanceUiScaleModeKey = 'ui_scale_mode';
const String appearanceUiScaleKey = 'ui_scale';

/// Bounds and quantum for the manual UI scale.
const double minUiScale = 0.85;
const double maxUiScale = 1.20;
const double uiScaleStep = 0.05;

/// Default palette id and the complete list of supported palette ids.
const String defaultPaletteId = 'hum_pear';
const List<String> appearancePaletteIds = [
  'hum_pear',
  'harbor_sky',
  'matcha_oat',
  'clay_paper',
];

enum UiScaleMode { auto, manual }

/// Returns a known palette id, falling back to [defaultPaletteId].
String normalizePaletteId(String? id) {
  final trimmed = id?.trim();
  return appearancePaletteIds.contains(trimmed) ? trimmed! : defaultPaletteId;
}

/// Normalizes a manual scale: non-finite input becomes 1.0, then the value is
/// clamped to [minUiScale]..[maxUiScale] and snapped to the nearest
/// [uiScaleStep].
double normalizeManualScale(double raw) {
  if (!raw.isFinite) return 1.0;
  final clamped = raw.clamp(minUiScale, maxUiScale).toDouble();
  final steps = (clamped / uiScaleStep + 1e-9).round();
  final snapped = (steps * uiScaleStep * 100).round() / 100;
  return snapped.clamp(minUiScale, maxUiScale).toDouble();
}

/// Formats a scale with up to two decimals, trimming trailing zeros while
/// keeping one decimal digit (e.g. 1.05 -> '1.05', 1.20 -> '1.2', 1.0 -> '1.0').
String _formatScale(double value) {
  var text = value.toStringAsFixed(2);
  if (text.endsWith('0')) text = text.substring(0, text.length - 1);
  if (text.endsWith('.')) text = '${text}0';
  return text;
}

/// User appearance settings: palette choice and UI scale mode/value.
class AppearanceConfig {
  final String paletteId;
  final UiScaleMode scaleMode;
  final double manualScale;

  const AppearanceConfig({
    this.paletteId = defaultPaletteId,
    this.scaleMode = UiScaleMode.auto,
    this.manualScale = 1.0,
  });

  static const AppearanceConfig defaults = AppearanceConfig(
    paletteId: defaultPaletteId,
    scaleMode: UiScaleMode.auto,
    manualScale: 1.0,
  );

  /// Parses persisted settings tolerantly: unknown palettes fall back to
  /// `hum_pear`, invalid modes to `auto`, and missing/invalid/out-of-range
  /// scales to 1.0.
  factory AppearanceConfig.fromSettings(Map<String, String> settings) {
    final paletteId = normalizePaletteId(settings[appearanceThemePaletteKey]);
    final rawMode = settings[appearanceUiScaleModeKey]?.trim();
    final scaleMode = rawMode == UiScaleMode.manual.name
        ? UiScaleMode.manual
        : UiScaleMode.auto;

    final rawScale = settings[appearanceUiScaleKey]?.trim();
    final parsed = rawScale == null ? null : double.tryParse(rawScale);
    final double manualScale;
    if (parsed == null ||
        !parsed.isFinite ||
        parsed < minUiScale ||
        parsed > maxUiScale) {
      manualScale = 1.0;
    } else {
      manualScale = normalizeManualScale(parsed);
    }

    return AppearanceConfig(
      paletteId: paletteId,
      scaleMode: scaleMode,
      manualScale: manualScale,
    );
  }

  Map<String, String> toSettingsMap() => {
    appearanceThemePaletteKey: normalizePaletteId(paletteId),
    appearanceUiScaleModeKey: scaleMode.name,
    appearanceUiScaleKey: _formatScale(normalizeManualScale(manualScale)),
  };

  AppearanceConfig copyWith({
    String? paletteId,
    UiScaleMode? scaleMode,
    double? manualScale,
  }) {
    return AppearanceConfig(
      paletteId: normalizePaletteId(paletteId ?? this.paletteId),
      scaleMode: scaleMode ?? this.scaleMode,
      manualScale: normalizeManualScale(manualScale ?? this.manualScale),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AppearanceConfig &&
            other.runtimeType == runtimeType &&
            other.paletteId == paletteId &&
            other.scaleMode == scaleMode &&
            other.manualScale == manualScale;
  }

  @override
  int get hashCode => Object.hash(paletteId, scaleMode, manualScale);

  @override
  String toString() =>
      'AppearanceConfig(paletteId: $paletteId, scaleMode: $scaleMode, '
      'manualScale: $manualScale)';
}

/// Automatic UI scale tiers keyed by the screen's shortest side in logical
/// pixels.
double autoUiScaleForShortestSide(double shortestSide) {
  if (shortestSide < 340) return 0.90;
  if (shortestSide < 360) return 0.95;
  if (shortestSide < 430) return 1.00;
  if (shortestSide < 600) return 1.05;
  return 1.08;
}

/// Resolves the effective UI scale for [screenSize] under [config].
double resolveUiScale(Size screenSize, AppearanceConfig config) {
  if (config.scaleMode == UiScaleMode.manual) {
    return normalizeManualScale(config.manualScale);
  }
  final shortestSide = math.min(screenSize.width, screenSize.height);
  return autoUiScaleForShortestSide(shortestSide);
}
