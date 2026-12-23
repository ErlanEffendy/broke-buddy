import 'package:broke_buddy/ui/hum.dart';
import 'package:broke_buddy/ui/theme.dart';
import 'package:broke_buddy/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('buildAppTheme', () {
    const palettes = <String, HumPalette>{
      'hum_pear': HumPalettes.pear,
      'harbor_sky': HumPalettes.sky,
      'matcha_oat': HumPalettes.matcha,
      'clay_paper': HumPalettes.clay,
    };

    for (final entry in palettes.entries) {
      testWidgets('${entry.key} registers palette and drives theme colors', (
        tester,
      ) async {
        final palette = entry.value;
        late ThemeData seenTheme;
        late HumPalette seenPalette;
        await tester.pumpWidget(
          MaterialApp(
            theme: buildAppTheme(palette),
            home: Builder(
              builder: (context) {
                seenTheme = Theme.of(context);
                seenPalette = context.hum;
                return const SizedBox.shrink();
              },
            ),
          ),
        );

        expect(seenTheme.extension<HumPalette>(), same(palette));
        expect(seenPalette, same(palette));

        final scheme = seenTheme.colorScheme;
        expect(scheme.primary, palette.pear);
        expect(scheme.onPrimary, palette.ink);
        expect(scheme.primaryContainer, palette.pear);
        expect(scheme.onPrimaryContainer, palette.ink);
        expect(scheme.secondary, palette.blue);
        expect(scheme.onSecondary, palette.card);
        expect(scheme.secondaryContainer, palette.sugar);
        expect(scheme.onSecondaryContainer, palette.ink);
        expect(scheme.tertiary, palette.mintDeep);
        expect(scheme.onTertiary, palette.card);
        expect(scheme.tertiaryContainer, palette.mintSoft);
        expect(scheme.onTertiaryContainer, palette.ink);
        expect(scheme.error, palette.danger);
        expect(scheme.onError, palette.card);
        expect(scheme.errorContainer, palette.dangerSoft);
        expect(scheme.onErrorContainer, palette.ink);
        expect(scheme.surface, palette.card);
        expect(scheme.onSurface, palette.ink);
        expect(scheme.onSurfaceVariant, palette.muted);
        expect(scheme.outline, palette.muted);
        expect(scheme.outlineVariant, palette.rule);
        expect(scheme.shadow, palette.ink);
        expect(scheme.scrim, palette.ink);
        expect(scheme.inverseSurface, palette.ink);
        expect(scheme.onInverseSurface, palette.paper);
        expect(scheme.inversePrimary, palette.pear);
        expect(scheme.surfaceTint, palette.transparent);

        expect(seenTheme.scaffoldBackgroundColor, palette.transparent);
        expect(seenTheme.highlightColor, palette.ink.withAlpha(12));
        expect(seenTheme.hoverColor, palette.ink.withAlpha(10));
        expect(seenTheme.focusColor, palette.focus.withAlpha(26));
        expect(seenTheme.dividerColor, palette.rule);

        expect(seenTheme.appBarTheme.backgroundColor, palette.transparent);
        expect(seenTheme.appBarTheme.surfaceTintColor, palette.transparent);
        expect(seenTheme.appBarTheme.elevation, 0);
        expect(seenTheme.appBarTheme.scrolledUnderElevation, 0);
        final overlay = seenTheme.appBarTheme.systemOverlayStyle;
        expect(overlay?.statusBarColor, palette.transparent);
        expect(overlay?.systemNavigationBarColor, palette.paper);

        expect(seenTheme.cardTheme.color, palette.card);
        expect(seenTheme.cardTheme.elevation, 0);
        final cardShape = seenTheme.cardTheme.shape! as RoundedRectangleBorder;
        expect(cardShape.borderRadius, BorderRadius.circular(24));

        final input = seenTheme.inputDecorationTheme;
        expect(input.filled, isTrue);
        expect(input.fillColor, palette.card);
        expect(input.hintStyle?.color, palette.muted);
        expect(input.labelStyle?.color, palette.muted);
        expect(input.helperStyle?.color, palette.muted);
        expect(input.errorStyle?.color, palette.danger);
        expect(input.prefixStyle?.color, palette.muted);
        expect(input.border?.borderSide.color, palette.muted);
        expect(input.enabledBorder?.borderSide.color, palette.muted);
        expect(input.enabledBorder?.borderSide.width, 1.2);
        expect(input.focusedBorder?.borderSide.color, palette.focus);
        expect(input.focusedBorder?.borderSide.width, 2.2);
        expect(input.errorBorder?.borderSide.color, palette.danger);
        expect(input.focusedErrorBorder?.borderSide.color, palette.danger);

        final filledButton = seenTheme.filledButtonTheme.style!;
        expect(
          filledButton.backgroundColor?.resolve(const <WidgetState>{}),
          palette.pear,
        );
        expect(
          filledButton.foregroundColor?.resolve(const <WidgetState>{}),
          palette.ink,
        );
        expect(
          filledButton.overlayColor?.resolve(const <WidgetState>{}),
          palette.ink.withAlpha(22),
        );

        final outlinedButton = seenTheme.outlinedButtonTheme.style!;
        expect(
          outlinedButton.backgroundColor?.resolve(const <WidgetState>{}),
          palette.card,
        );
        expect(
          outlinedButton.foregroundColor?.resolve(const <WidgetState>{}),
          palette.ink,
        );
        expect(
          outlinedButton.side?.resolve(const <WidgetState>{})?.color,
          palette.edge,
        );
        expect(outlinedButton.side?.resolve(const <WidgetState>{})?.width, 1.2);

        final textButton = seenTheme.textButtonTheme.style!;
        expect(
          textButton.foregroundColor?.resolve(const <WidgetState>{}),
          palette.blue,
        );
        expect(
          textButton.overlayColor?.resolve(const <WidgetState>{}),
          palette.blue.withAlpha(20),
        );

        expect(seenTheme.iconTheme.color, palette.ink);
        expect(seenTheme.iconTheme.size, 22);
        final iconButton = seenTheme.iconButtonTheme.style!;
        expect(
          iconButton.foregroundColor?.resolve(const <WidgetState>{}),
          palette.ink,
        );

        final chip = seenTheme.chipTheme;
        expect(chip.backgroundColor, palette.card);
        expect(chip.selectedColor, palette.ink);
        expect(chip.secondarySelectedColor, palette.ink);
        expect(chip.disabledColor, palette.paper3);
        expect(chip.checkmarkColor, palette.paper);
        expect(chip.side?.color, palette.edge);
        expect(chip.labelStyle?.color, palette.ink);
        expect(chip.labelStyle?.fontSize, 13.5);
        expect(chip.secondaryLabelStyle?.color, palette.paper);

        final nav = seenTheme.navigationBarTheme;
        expect(nav.backgroundColor, palette.transparent);
        expect(nav.surfaceTintColor, palette.transparent);
        expect(nav.indicatorColor, palette.ink);
        expect(nav.height, 68);
        expect(
          nav.labelTextStyle?.resolve(const <WidgetState>{
            WidgetState.selected,
          })?.color,
          palette.ink,
        );
        expect(
          nav.labelTextStyle?.resolve(const <WidgetState>{})?.color,
          palette.muted,
        );
        expect(
          nav.iconTheme?.resolve(const <WidgetState>{
            WidgetState.selected,
          })?.color,
          palette.paper,
        );
        expect(
          nav.iconTheme?.resolve(const <WidgetState>{})?.color,
          palette.muted,
        );

        expect(seenTheme.bottomSheetTheme.backgroundColor, palette.transparent);
        expect(
          seenTheme.bottomSheetTheme.modalBackgroundColor,
          palette.transparent,
        );
        expect(seenTheme.dialogTheme.backgroundColor, palette.card);
        expect(seenTheme.dialogTheme.contentTextStyle?.color, palette.muted);
        expect(seenTheme.snackBarTheme.backgroundColor, palette.ink);
        expect(seenTheme.snackBarTheme.contentTextStyle?.color, palette.paper);
        expect(seenTheme.dividerTheme.color, palette.rule);
        expect(seenTheme.datePickerTheme.backgroundColor, palette.paper2);
        expect(seenTheme.datePickerTheme.headerBackgroundColor, palette.paper2);
        expect(seenTheme.datePickerTheme.headerForegroundColor, palette.ink);
        expect(seenTheme.popupMenuTheme.color, palette.card);
        expect(seenTheme.progressIndicatorTheme.color, palette.blue);
        expect(
          seenTheme.progressIndicatorTheme.linearTrackColor,
          palette.paper3,
        );
        expect(seenTheme.textSelectionTheme.cursorColor, palette.blue);
        expect(
          seenTheme.textSelectionTheme.selectionColor,
          palette.pear.withAlpha(120),
        );
        expect(seenTheme.textSelectionTheme.selectionHandleColor, palette.blue);
        final tooltipDecoration =
            seenTheme.tooltipTheme.decoration! as BoxDecoration;
        expect(tooltipDecoration.color, palette.ink);
        expect(seenTheme.tooltipTheme.textStyle?.color, palette.paper);
      });
    }

    testWidgets('pear keeps legacy typography sizes and weights', (
      tester,
    ) async {
      late TextTheme textTheme;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(HumPalettes.pear),
          home: Builder(
            builder: (context) {
              textTheme = Theme.of(context).textTheme;
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(textTheme.displaySmall?.fontFamily, 'Chillax');
      expect(textTheme.displaySmall?.fontWeight, FontWeight.w600);
      expect(textTheme.displaySmall?.fontSize, 34);
      expect(textTheme.displaySmall?.height, 1.06);
      expect(textTheme.displaySmall?.letterSpacing, -0.8);
      expect(textTheme.displaySmall?.color, HumPalettes.pear.ink);

      expect(textTheme.headlineMedium?.fontSize, 28);
      expect(textTheme.headlineSmall?.fontSize, 24);
      expect(textTheme.titleLarge?.fontSize, 21);
      expect(textTheme.titleMedium?.fontSize, 17);
      expect(textTheme.titleSmall?.fontSize, 15);
      expect(textTheme.bodyLarge?.fontSize, 16);
      expect(textTheme.bodyMedium?.fontSize, 15);
      expect(textTheme.bodySmall?.fontSize, 13);
      expect(textTheme.bodySmall?.color, HumPalettes.pear.muted);
      expect(textTheme.labelLarge?.fontSize, 14.5);
      expect(textTheme.labelMedium?.fontSize, 13);
      expect(textTheme.labelLarge?.color, HumPalettes.pear.ink);
      expect(textTheme.labelMedium?.color, HumPalettes.pear.muted);
      expect(textTheme.labelSmall?.color, HumPalettes.pear.muted);
    });
  });

  group('core widgets', () {
    test('budget status helpers default to pear and accept a palette', () {
      expect(budgetStatusColor(1.2), HumPalettes.pear.danger);
      expect(budgetStatusColor(0.9), HumPalettes.pear.amberInk);
      expect(budgetStatusColor(0.5), HumPalettes.pear.mintDeep);
      expect(budgetStatusSoftColor(1.2), HumPalettes.pear.dangerSoft);
      expect(budgetStatusSoftColor(0.9), HumPalettes.pear.sandSoft);
      expect(budgetStatusSoftColor(0.5), HumPalettes.pear.mintSoft);

      expect(budgetStatusColor(1.2, HumPalettes.sky), HumPalettes.sky.danger);
      expect(
        budgetStatusColor(0.9, HumPalettes.matcha),
        HumPalettes.matcha.amberInk,
      );
      expect(
        budgetStatusColor(0.5, HumPalettes.clay),
        HumPalettes.clay.mintDeep,
      );
      expect(
        budgetStatusSoftColor(1.2, HumPalettes.sky),
        HumPalettes.sky.dangerSoft,
      );
      expect(
        budgetStatusSoftColor(0.9, HumPalettes.matcha),
        HumPalettes.matcha.sandSoft,
      );
      expect(
        budgetStatusSoftColor(0.5, HumPalettes.clay),
        HumPalettes.clay.mintSoft,
      );
    });

    testWidgets('widget defaults resolve from the active palette', (
      tester,
    ) async {
      const palette = HumPalettes.sky;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(palette),
          home: const Scaffold(
            body: Column(
              children: [
                HumPressButton(label: 'Save', onPressed: null),
                HumSelectPill(label: 'Pill', selected: false, onTap: null),
                HumSelectPill(label: 'On', selected: true, onTap: null),
                Pill(label: 'Tag'),
                TapeStrip(),
                TornPaper(child: SizedBox(width: 10, height: 10)),
                AppCard(
                  padding: EdgeInsets.zero,
                  child: SizedBox(width: 10, height: 10),
                ),
                BudgetBar(ratio: 1.2),
              ],
            ),
          ),
        ),
      );

      final buttonSurface = tester.widget<PaperSurface>(
        find.descendant(
          of: find.byType(HumPressButton),
          matching: find.byType(PaperSurface),
        ),
      );
      expect(buttonSurface.color, palette.pear);

      final pillSurfaces = tester
          .widgetList<PaperSurface>(
            find.descendant(
              of: find.byType(HumSelectPill),
              matching: find.byType(PaperSurface),
            ),
          )
          .toList();
      expect(pillSurfaces, hasLength(2));
      expect(pillSurfaces[0].color, palette.card);
      expect(pillSurfaces[1].color, palette.ink);

      final pillTexts = tester
          .widgetList<Text>(
            find.descendant(
              of: find.byType(HumSelectPill),
              matching: find.byType(Text),
            ),
          )
          .toList();
      expect(pillTexts[0].style?.color, palette.ink);
      expect(pillTexts[1].style?.color, palette.paper);

      final tagSurface = tester.widget<Container>(
        find.descendant(
          of: find.byType(Pill),
          matching: find.byType(Container),
        ),
      );
      expect((tagSurface.decoration! as BoxDecoration).color, palette.paper2);
      final tagText = tester.widget<Text>(
        find.descendant(of: find.byType(Pill), matching: find.byType(Text)),
      );
      expect(tagText.style?.color, palette.ink2);

      final tapeContainer = tester.widget<Container>(
        find.descendant(
          of: find.byType(TapeStrip),
          matching: find.byType(Container),
        ),
      );
      expect(
        (tapeContainer.decoration! as BoxDecoration).color,
        palette.sand.withAlpha(205),
      );

      final tornSurface = tester.widget<PaperSurface>(
        find.descendant(
          of: find.byType(TornPaper),
          matching: find.byType(PaperSurface),
        ),
      );
      expect(tornSurface.color, palette.paper);

      final cardSurface = tester.widget<PaperSurface>(
        find.descendant(
          of: find.byType(AppCard),
          matching: find.byType(PaperSurface),
        ),
      );
      expect(cardSurface.color, palette.card);

      final budgetBoxes = tester
          .widgetList<ColoredBox>(
            find.descendant(
              of: find.byType(BudgetBar),
              matching: find.byType(ColoredBox),
            ),
          )
          .toList();
      expect(
        budgetBoxes.any((box) => box.color == palette.danger),
        isTrue,
      );
      final budgetTrack = tester.widget<Container>(
        find.descendant(
          of: find.byType(BudgetBar),
          matching: find.byType(Container),
        ),
      );
      expect(budgetTrack.color, palette.paper3);
    });
  });
}
