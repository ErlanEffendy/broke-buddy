import 'package:broke_buddy/domain/appearance.dart';
import 'package:broke_buddy/ui/hum_palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppearanceConfig', () {
    test('defaults use hum_pear, auto mode and 1.0 scale', () {
      expect(AppearanceConfig.defaults.paletteId, 'hum_pear');
      expect(AppearanceConfig.defaults.scaleMode, UiScaleMode.auto);
      expect(AppearanceConfig.defaults.manualScale, 1.0);

      const bare = AppearanceConfig();
      expect(bare, AppearanceConfig.defaults);
      expect(bare.hashCode, AppearanceConfig.defaults.hashCode);

      expect(AppearanceConfig.defaults.toSettingsMap(), const {
        appearanceThemePaletteKey: 'hum_pear',
        appearanceUiScaleModeKey: 'auto',
        appearanceUiScaleKey: '1.0',
      });
    });

    test('fromSettings tolerates missing and invalid values', () {
      expect(
        AppearanceConfig.fromSettings(const {}),
        AppearanceConfig.defaults,
      );

      final unknown = AppearanceConfig.fromSettings(const {
        appearanceThemePaletteKey: 'neon_void',
        appearanceUiScaleModeKey: 'sideways',
        appearanceUiScaleKey: 'not-a-number',
      });
      expect(unknown, AppearanceConfig.defaults);

      for (final bad in [
        '',
        'abc',
        'NaN',
        'Infinity',
        '-Infinity',
        '0.5',
        '0.84',
        '1.21',
        '2.0',
        '-1',
      ]) {
        final config = AppearanceConfig.fromSettings({
          appearanceUiScaleKey: bad,
        });
        expect(
          config.manualScale,
          1.0,
          reason: 'ui_scale "$bad" should fall back to 1.0',
        );
      }
    });

    test('fromSettings parses valid values tolerantly', () {
      final parsed = AppearanceConfig.fromSettings(const {
        appearanceThemePaletteKey: 'clay_paper',
        appearanceUiScaleModeKey: 'manual',
        appearanceUiScaleKey: '1.15',
      });
      expect(parsed.paletteId, 'clay_paper');
      expect(parsed.scaleMode, UiScaleMode.manual);
      expect(parsed.manualScale, 1.15);

      final trimmed = AppearanceConfig.fromSettings(const {
        appearanceThemePaletteKey: ' harbor_sky ',
        appearanceUiScaleModeKey: ' manual ',
        appearanceUiScaleKey: ' 1.05 ',
      });
      expect(trimmed.paletteId, 'harbor_sky');
      expect(trimmed.scaleMode, UiScaleMode.manual);
      expect(trimmed.manualScale, 1.05);

      final snapped = AppearanceConfig.fromSettings(const {
        appearanceUiScaleKey: '1.03',
      });
      expect(snapped.scaleMode, UiScaleMode.auto);
      expect(snapped.manualScale, 1.05);

      final edges = AppearanceConfig.fromSettings(const {
        appearanceUiScaleKey: '0.85',
      });
      expect(edges.manualScale, 0.85);

      final upper = AppearanceConfig.fromSettings(const {
        appearanceUiScaleKey: '1.20',
      });
      expect(upper.manualScale, 1.2);
    });

    test('serializes keys and formats scale with trimmed decimals', () {
      const config = AppearanceConfig(
        paletteId: 'harbor_sky',
        scaleMode: UiScaleMode.manual,
        manualScale: 1.05,
      );
      expect(config.toSettingsMap(), const {
        'theme_palette': 'harbor_sky',
        'ui_scale_mode': 'manual',
        'ui_scale': '1.05',
      });
      expect(AppearanceConfig.fromSettings(config.toSettingsMap()), config);

      String scaleText(double value) => AppearanceConfig(
        paletteId: 'hum_pear',
        scaleMode: UiScaleMode.manual,
        manualScale: value,
      ).toSettingsMap()[appearanceUiScaleKey]!;

      expect(scaleText(1.2), '1.2');
      expect(scaleText(0.9), '0.9');
      expect(scaleText(1.0), '1.0');
      expect(scaleText(1.05), '1.05');
      expect(scaleText(1.15), '1.15');
      expect(scaleText(0.85), '0.85');

      final caseCheck = AppearanceConfig.fromSettings(
        AppearanceConfig(
          paletteId: 'matcha_oat',
          scaleMode: UiScaleMode.manual,
          manualScale: 1.2,
        ).toSettingsMap(),
      );
      expect(caseCheck.paletteId, 'matcha_oat');
      expect(caseCheck.scaleMode, UiScaleMode.manual);
      expect(caseCheck.manualScale, 1.2);
    });

    test('copyWith, equality and hashCode', () {
      const base = AppearanceConfig.defaults;
      final changed = base.copyWith(paletteId: 'matcha_oat');
      expect(changed.paletteId, 'matcha_oat');
      expect(changed.scaleMode, UiScaleMode.auto);
      expect(changed.manualScale, 1.0);
      expect(changed, isNot(base));

      final manual = changed.copyWith(
        scaleMode: UiScaleMode.manual,
        manualScale: 1.18,
      );
      expect(manual.scaleMode, UiScaleMode.manual);
      expect(manual.manualScale, 1.2);

      final normalized = base.copyWith(paletteId: 'unknown', manualScale: 2.0);
      expect(normalized.paletteId, 'hum_pear');
      expect(normalized.manualScale, 1.2);

      const a = AppearanceConfig(
        paletteId: 'harbor_sky',
        scaleMode: UiScaleMode.manual,
        manualScale: 1.05,
      );
      const b = AppearanceConfig(
        paletteId: 'harbor_sky',
        scaleMode: UiScaleMode.manual,
        manualScale: 1.05,
      );
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a == base, isFalse);
      expect(a == a.copyWith(scaleMode: UiScaleMode.auto), isFalse);
    });
  });

  group('UI scale math', () {
    test(
      'normalizeManualScale handles non-finite values, clamps and snaps',
      () {
        expect(normalizeManualScale(double.nan), 1.0);
        expect(normalizeManualScale(double.infinity), 1.0);
        expect(normalizeManualScale(double.negativeInfinity), 1.0);

        expect(normalizeManualScale(0.10), 0.85);
        expect(normalizeManualScale(-3), 0.85);
        expect(normalizeManualScale(0.85), 0.85);
        expect(normalizeManualScale(0.874), 0.85);
        expect(normalizeManualScale(0.875), 0.9);

        expect(normalizeManualScale(1.025), 1.05);
        expect(normalizeManualScale(1.03), 1.05);
        expect(normalizeManualScale(1.05), 1.05);
        expect(normalizeManualScale(1.07), 1.05);
        expect(normalizeManualScale(1.075), 1.1);
        expect(normalizeManualScale(1.08), 1.1);
        expect(normalizeManualScale(1.15), 1.15);
        expect(normalizeManualScale(1.18), 1.2);
        expect(normalizeManualScale(1.20), 1.2);
        expect(normalizeManualScale(5), 1.2);
      },
    );

    test('autoUiScaleForShortestSide uses exact tier boundaries', () {
      expect(autoUiScaleForShortestSide(320), 0.90);
      expect(autoUiScaleForShortestSide(339.99), 0.90);
      expect(autoUiScaleForShortestSide(340), 0.95);
      expect(autoUiScaleForShortestSide(359.99), 0.95);
      expect(autoUiScaleForShortestSide(360), 1.00);
      expect(autoUiScaleForShortestSide(390), 1.00);
      expect(autoUiScaleForShortestSide(429.99), 1.00);
      expect(autoUiScaleForShortestSide(430), 1.05);
      expect(autoUiScaleForShortestSide(599.99), 1.05);
      expect(autoUiScaleForShortestSide(600), 1.08);
      expect(autoUiScaleForShortestSide(800), 1.08);
    });

    test('resolveUiScale uses portrait or landscape shortest side in auto', () {
      const auto = AppearanceConfig.defaults;
      expect(resolveUiScale(const Size(390, 844), auto), 1.0);
      expect(resolveUiScale(const Size(844, 390), auto), 1.0);
      expect(resolveUiScale(const Size(320, 844), auto), 0.90);
      expect(resolveUiScale(const Size(844, 320), auto), 0.90);
      expect(resolveUiScale(const Size(340, 844), auto), 0.95);
      expect(resolveUiScale(const Size(844, 340), auto), 0.95);
      expect(resolveUiScale(const Size(844, 430), auto), 1.05);
      expect(resolveUiScale(const Size(600, 1024), auto), 1.08);
    });

    test('resolveUiScale uses normalized manualScale in manual mode', () {
      expect(
        resolveUiScale(
          const Size(390, 844),
          const AppearanceConfig(
            scaleMode: UiScaleMode.manual,
            manualScale: 1.15,
          ),
        ),
        1.15,
      );
      expect(
        resolveUiScale(
          const Size(320, 844),
          const AppearanceConfig(
            scaleMode: UiScaleMode.manual,
            manualScale: 0.25,
          ),
        ),
        0.85,
      );
      expect(
        resolveUiScale(
          const Size(320, 844),
          const AppearanceConfig(
            scaleMode: UiScaleMode.manual,
            manualScale: 1.18,
          ),
        ),
        1.2,
      );
    });
  });

  group('HumPalette', () {
    test('hum_pear matches the current AppColors values', () {
      const p = HumPalettes.pear;
      expect(p.paper, const Color(0xFFF7F5EC));
      expect(p.paper2, const Color(0xFFF0EDE0));
      expect(p.paper3, const Color(0xFFE6E1D1));
      expect(p.card, const Color(0xFFFCFBF6));
      expect(p.fringe, const Color(0xFFFEFCF8));
      expect(p.edge, const Color(0xFFD2C6AA));
      expect(p.rule, const Color(0xFFD7D4C9));
      expect(p.ink, const Color(0xFF12161C));
      expect(p.ink2, const Color(0xFF272C32));
      expect(p.muted, const Color(0xFF565B63));
      expect(p.pear, const Color(0xFFF7D21A));
      expect(p.pearDeep, const Color(0xFFC9A000));
      expect(p.blue, const Color(0xFF005A9C));
      expect(p.focus, const Color(0xFF005A9C));
      expect(p.coral, const Color(0xFFFF5E63));
      expect(p.mint, const Color(0xFF70E093));
      expect(p.mintDeep, const Color(0xFF00713E));
      expect(p.mintSoft, const Color(0xFFD4F1D8));
      expect(p.sugar, const Color(0xFFC6DFEF));
      expect(p.hill1, const Color(0xFFEBF0DA));
      expect(p.hill2, const Color(0xFFD6EACC));
      expect(p.leaf, const Color(0xFF36A558));
      expect(p.kraft, const Color(0xFFAE7D52));
      expect(p.sand, const Color(0xFFD9AC69));
      expect(p.sandSoft, const Color(0xFFF6E6CB));
      expect(p.sandLight, const Color(0xFFEFD4A3));
      expect(p.amberInk, const Color(0xFF6E461A));
      expect(p.danger, const Color(0xFFAC1922));
      expect(p.dangerSoft, const Color(0xFFFFDFDC));
    });

    test('palette ids and lookup fall back to hum_pear', () {
      expect(HumPalettes.ids, const [
        'hum_pear',
        'harbor_sky',
        'matcha_oat',
        'clay_paper',
      ]);
      expect(HumPalettes.ids, appearancePaletteIds);
      expect(HumPalettes.values.keys.toList(), HumPalettes.ids);
      expect(HumPalettes.byId('hum_pear'), same(HumPalettes.pear));
      expect(HumPalettes.byId('harbor_sky'), same(HumPalettes.sky));
      expect(HumPalettes.byId('matcha_oat'), same(HumPalettes.matcha));
      expect(HumPalettes.byId('clay_paper'), same(HumPalettes.clay));
      expect(HumPalettes.byId('bogus'), same(HumPalettes.pear));
      expect(HumPalettes.byId(null), same(HumPalettes.pear));
    });

    test('all palettes are fully defined, aliased and distinct', () {
      const palettes = [
        HumPalettes.pear,
        HumPalettes.sky,
        HumPalettes.matcha,
        HumPalettes.clay,
      ];
      for (final p in palettes) {
        final fields = <Color>[
          p.paper,
          p.paper2,
          p.paper3,
          p.card,
          p.fringe,
          p.edge,
          p.rule,
          p.ink,
          p.ink2,
          p.muted,
          p.pear,
          p.pearDeep,
          p.blue,
          p.focus,
          p.coral,
          p.mint,
          p.mintDeep,
          p.mintSoft,
          p.sugar,
          p.hill1,
          p.hill2,
          p.leaf,
          p.kraft,
          p.sand,
          p.sandSoft,
          p.sandLight,
          p.amberInk,
          p.danger,
          p.dangerSoft,
        ];
        expect(fields.every((c) => c.a == 1.0), isTrue);
        expect(p.blue, p.focus);
        expect(p.transparent, const Color(0x00000000));
        expect(p.transparent.a, 0.0);
        expect(p.onPrimary, p.ink);
        expect(p.background, p.paper);
        expect(p.surface, p.card);
        expect(p.surfaceAlt, p.paper2);
        expect(p.border, p.rule);
        expect(p.borderStrong, p.edge);
        expect(p.primary, p.ink);
        expect(p.primaryDark, p.ink);
        expect(p.accent, p.pear);
        expect(p.accentDeep, p.pearDeep);
        expect(p.accentSoft, p.sandSoft);
        expect(p.accentBlue, p.blue);
        expect(p.blueSoft, p.sugar);
        expect(p.warning, p.amberInk);
        expect(p.warningSoft, p.sandSoft);
        expect(p.success, p.mintDeep);
        expect(p.successSoft, p.mintSoft);
        expect(p.purple, p.kraft);
        expect(p.purpleSoft, p.sandSoft);
        expect(p.groupFallback, p.card);
      }

      expect({for (final p in palettes) p.paper}.length, 4);
      expect({for (final p in palettes) p.ink}.length, 4);
      expect({for (final p in palettes) p.pear}.length, 4);
      expect({for (final p in palettes) p.blue}.length, 4);
      expect({for (final p in palettes) p.coral}.length, 4);

      expect(HumPalettes.sky.paper, const Color(0xFFF4F6F2));
      expect(HumPalettes.sky.blue, const Color(0xFF145A7A));
      expect(HumPalettes.sky.danger, const Color(0xFFA62029));
      expect(HumPalettes.matcha.paper, const Color(0xFFF5F4E9));
      expect(HumPalettes.matcha.coral, const Color(0xFFDD7A5D));
      expect(HumPalettes.matcha.kraft, const Color(0xFFA57D55));
      expect(HumPalettes.clay.paper, const Color(0xFFF8F3EA));
      expect(HumPalettes.clay.pear, const Color(0xFFEFC7A8));
      expect(HumPalettes.clay.sugar, const Color(0xFFD6E6EE));
    });

    test('copyWith replaces only requested roles', () {
      const base = HumPalettes.pear;
      final copy = base.copyWith(
        paper: const Color(0xFF010203),
        coral: const Color(0xFF040506),
      );
      expect(copy.paper, const Color(0xFF010203));
      expect(copy.coral, const Color(0xFF040506));
      expect(copy.card, base.card);
      expect(copy.ink, base.ink);
      expect(copy.pearDeep, base.pearDeep);
      expect(copy.blue, base.blue);
      expect(copy.dangerSoft, base.dangerSoft);
      expect(base.paper, const Color(0xFFF7F5EC));
    });

    test('lerp blends every role and clamps at endpoints', () {
      const a = HumPalettes.pear;
      const b = HumPalettes.sky;
      expect(a.lerp(null, 0.5), same(a));
      expect(a.lerp(b, 0), same(a));
      expect(a.lerp(b, 1), same(b));

      final mid = a.lerp(b, 0.5);
      expect(mid.paper, Color.lerp(a.paper, b.paper, 0.5));
      expect(mid.ink, Color.lerp(a.ink, b.ink, 0.5));
      expect(mid.pear, Color.lerp(a.pear, b.pear, 0.5));
      expect(mid.dangerSoft, Color.lerp(a.dangerSoft, b.dangerSoft, 0.5));

      final quarter = a.lerp(b, 0.25);
      final expected = <Color>[
        Color.lerp(a.paper, b.paper, 0.25)!,
        Color.lerp(a.paper2, b.paper2, 0.25)!,
        Color.lerp(a.paper3, b.paper3, 0.25)!,
        Color.lerp(a.card, b.card, 0.25)!,
        Color.lerp(a.fringe, b.fringe, 0.25)!,
        Color.lerp(a.edge, b.edge, 0.25)!,
        Color.lerp(a.rule, b.rule, 0.25)!,
        Color.lerp(a.ink, b.ink, 0.25)!,
        Color.lerp(a.ink2, b.ink2, 0.25)!,
        Color.lerp(a.muted, b.muted, 0.25)!,
        Color.lerp(a.pear, b.pear, 0.25)!,
        Color.lerp(a.pearDeep, b.pearDeep, 0.25)!,
        Color.lerp(a.blue, b.blue, 0.25)!,
        Color.lerp(a.focus, b.focus, 0.25)!,
        Color.lerp(a.coral, b.coral, 0.25)!,
        Color.lerp(a.mint, b.mint, 0.25)!,
        Color.lerp(a.mintDeep, b.mintDeep, 0.25)!,
        Color.lerp(a.mintSoft, b.mintSoft, 0.25)!,
        Color.lerp(a.sugar, b.sugar, 0.25)!,
        Color.lerp(a.hill1, b.hill1, 0.25)!,
        Color.lerp(a.hill2, b.hill2, 0.25)!,
        Color.lerp(a.leaf, b.leaf, 0.25)!,
        Color.lerp(a.kraft, b.kraft, 0.25)!,
        Color.lerp(a.sand, b.sand, 0.25)!,
        Color.lerp(a.sandSoft, b.sandSoft, 0.25)!,
        Color.lerp(a.sandLight, b.sandLight, 0.25)!,
        Color.lerp(a.amberInk, b.amberInk, 0.25)!,
        Color.lerp(a.danger, b.danger, 0.25)!,
        Color.lerp(a.dangerSoft, b.dangerSoft, 0.25)!,
      ];
      final actual = <Color>[
        quarter.paper,
        quarter.paper2,
        quarter.paper3,
        quarter.card,
        quarter.fringe,
        quarter.edge,
        quarter.rule,
        quarter.ink,
        quarter.ink2,
        quarter.muted,
        quarter.pear,
        quarter.pearDeep,
        quarter.blue,
        quarter.focus,
        quarter.coral,
        quarter.mint,
        quarter.mintDeep,
        quarter.mintSoft,
        quarter.sugar,
        quarter.hill1,
        quarter.hill2,
        quarter.leaf,
        quarter.kraft,
        quarter.sand,
        quarter.sandSoft,
        quarter.sandLight,
        quarter.amberInk,
        quarter.danger,
        quarter.dangerSoft,
      ];
      expect(actual, expected);
    });

    testWidgets('resolves the palette from the ThemeData extension', (
      tester,
    ) async {
      late HumPalette seen;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            extensions: const <ThemeExtension<dynamic>>[HumPalettes.sky],
          ),
          home: Builder(
            builder: (context) {
              seen = context.hum;
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(seen, same(HumPalettes.sky));
    });

    testWidgets('falls back to pear when the theme has no extension', (
      tester,
    ) async {
      late HumPalette seen;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              seen = HumPalette.of(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(seen, same(HumPalettes.pear));
    });
  });
}
