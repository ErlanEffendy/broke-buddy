import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'hum_palette.dart';

export 'hum_palette.dart';
export 'hum_tokens.dart';

ThemeData buildAppTheme(HumPalette palette) {
  const family = 'Chillax';

  final scheme = ColorScheme.light(
    primary: palette.pear,
    onPrimary: palette.ink,
    primaryContainer: palette.pear,
    onPrimaryContainer: palette.ink,
    secondary: palette.blue,
    onSecondary: palette.card,
    secondaryContainer: palette.sugar,
    onSecondaryContainer: palette.ink,
    tertiary: palette.mintDeep,
    onTertiary: palette.card,
    tertiaryContainer: palette.mintSoft,
    onTertiaryContainer: palette.ink,
    error: palette.danger,
    onError: palette.card,
    errorContainer: palette.dangerSoft,
    onErrorContainer: palette.ink,
    surface: palette.card,
    onSurface: palette.ink,
    onSurfaceVariant: palette.muted,
    outline: palette.muted,
    outlineVariant: palette.rule,
    shadow: palette.ink,
    scrim: palette.ink,
    inverseSurface: palette.ink,
    onInverseSurface: palette.paper,
    inversePrimary: palette.pear,
    surfaceTint: palette.transparent,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    fontFamily: family,
    colorScheme: scheme,
    scaffoldBackgroundColor: palette.transparent,
    splashFactory: NoSplash.splashFactory,
    highlightColor: palette.ink.withAlpha(12),
    hoverColor: palette.ink.withAlpha(10),
    focusColor: palette.focus.withAlpha(26),
    dividerColor: palette.rule,
  );

  final textTheme = base.textTheme
      .apply(
        fontFamily: family,
        bodyColor: palette.ink,
        displayColor: palette.ink,
      )
      .copyWith(
        displaySmall: TextStyle(
          fontFamily: family,
          fontWeight: FontWeight.w600,
          fontSize: 34,
          height: 1.06,
          letterSpacing: -0.8,
          color: palette.ink,
        ),
        headlineMedium: TextStyle(
          fontFamily: family,
          fontWeight: FontWeight.w600,
          fontSize: 28,
          height: 1.1,
          letterSpacing: -0.6,
          color: palette.ink,
        ),
        headlineSmall: TextStyle(
          fontFamily: family,
          fontWeight: FontWeight.w600,
          fontSize: 24,
          height: 1.15,
          letterSpacing: -0.4,
          color: palette.ink,
        ),
        titleLarge: TextStyle(
          fontFamily: family,
          fontWeight: FontWeight.w600,
          fontSize: 21,
          height: 1.2,
          letterSpacing: -0.3,
          color: palette.ink,
        ),
        titleMedium: TextStyle(
          fontFamily: family,
          fontWeight: FontWeight.w600,
          fontSize: 17,
          height: 1.25,
          letterSpacing: -0.2,
          color: palette.ink,
        ),
        titleSmall: TextStyle(
          fontFamily: family,
          fontWeight: FontWeight.w600,
          fontSize: 15,
          height: 1.3,
          color: palette.ink,
        ),
        bodyLarge: TextStyle(
          fontFamily: family,
          fontWeight: FontWeight.w500,
          fontSize: 16,
          height: 1.5,
          color: palette.ink,
        ),
        bodyMedium: TextStyle(
          fontFamily: family,
          fontWeight: FontWeight.w500,
          fontSize: 15,
          height: 1.45,
          color: palette.ink,
        ),
        bodySmall: TextStyle(
          fontFamily: family,
          fontWeight: FontWeight.w500,
          fontSize: 13,
          height: 1.4,
          color: palette.muted,
        ),
        labelLarge: TextStyle(
          fontFamily: family,
          fontWeight: FontWeight.w600,
          fontSize: 14.5,
          height: 1.2,
          color: palette.ink,
        ),
        labelMedium: TextStyle(
          fontFamily: family,
          fontWeight: FontWeight.w600,
          fontSize: 13,
          height: 1.2,
          color: palette.muted,
        ),
        labelSmall: TextStyle(
          fontFamily: family,
          fontWeight: FontWeight.w600,
          fontSize: 12,
          height: 1.2,
          color: palette.muted,
        ),
      );

  return base.copyWith(
    extensions: <ThemeExtension<dynamic>>[palette],
    textTheme: textTheme,
    appBarTheme: AppBarTheme(
      backgroundColor: palette.transparent,
      surfaceTintColor: palette.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: palette.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: palette.paper,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
    ),
    cardTheme: CardThemeData(
      color: palette.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: palette.card,
      hintStyle: TextStyle(color: palette.muted, fontWeight: FontWeight.w500),
      labelStyle: TextStyle(color: palette.muted, fontWeight: FontWeight.w500),
      helperStyle: TextStyle(
        color: palette.muted,
        fontWeight: FontWeight.w500,
        fontSize: 12.5,
        height: 1.35,
      ),
      errorStyle: TextStyle(
        color: palette.danger,
        fontWeight: FontWeight.w500,
        fontSize: 12.5,
      ),
      prefixStyle: TextStyle(color: palette.muted, fontWeight: FontWeight.w600),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: palette.muted, width: 1.2),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: palette.muted, width: 1.2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: palette.focus, width: 2.2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: palette.danger, width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: palette.danger, width: 2.2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStatePropertyAll(palette.pear),
        foregroundColor: WidgetStatePropertyAll(palette.ink),
        overlayColor: WidgetStatePropertyAll(palette.ink.withAlpha(22)),
        minimumSize: const WidgetStatePropertyAll(Size(64, 50)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        ),
        elevation: const WidgetStatePropertyAll(0),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        textStyle: WidgetStatePropertyAll(
          TextStyle(
            fontFamily: family,
            fontWeight: FontWeight.w600,
            fontSize: 15,
          ),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStatePropertyAll(palette.card),
        foregroundColor: WidgetStatePropertyAll(palette.ink),
        overlayColor: WidgetStatePropertyAll(palette.ink.withAlpha(14)),
        minimumSize: const WidgetStatePropertyAll(Size(64, 50)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        ),
        side: WidgetStatePropertyAll(
          BorderSide(color: palette.edge, width: 1.2),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        textStyle: WidgetStatePropertyAll(
          TextStyle(
            fontFamily: family,
            fontWeight: FontWeight.w600,
            fontSize: 14.5,
          ),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStatePropertyAll(palette.blue),
        overlayColor: WidgetStatePropertyAll(palette.blue.withAlpha(20)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        textStyle: WidgetStatePropertyAll(
          TextStyle(
            fontFamily: family,
            fontWeight: FontWeight.w600,
            fontSize: 14.5,
          ),
        ),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStatePropertyAll(palette.ink),
        overlayColor: WidgetStatePropertyAll(palette.ink.withAlpha(18)),
        shape: const WidgetStatePropertyAll(CircleBorder()),
      ),
    ),
    iconTheme: IconThemeData(color: palette.ink, size: 22),
    chipTheme: ChipThemeData(
      backgroundColor: palette.card,
      selectedColor: palette.ink,
      secondarySelectedColor: palette.ink,
      disabledColor: palette.paper3,
      checkmarkColor: palette.paper,
      side: BorderSide(color: palette.edge),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      labelStyle: TextStyle(
        fontFamily: family,
        color: palette.ink,
        fontWeight: FontWeight.w600,
        fontSize: 13.5,
      ),
      secondaryLabelStyle: TextStyle(
        fontFamily: family,
        color: palette.paper,
        fontWeight: FontWeight.w600,
        fontSize: 13.5,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: palette.transparent,
      elevation: 0,
      height: 68,
      indicatorColor: palette.ink,
      surfaceTintColor: palette.transparent,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontFamily: family,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: selected ? palette.ink : palette.muted,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          size: 22,
          color: selected ? palette.paper : palette.muted,
        );
      }),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: palette.transparent,
      surfaceTintColor: palette.transparent,
      modalBackgroundColor: palette.transparent,
      elevation: 0,
      modalElevation: 0,
      shape: const RoundedRectangleBorder(),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: palette.card,
      surfaceTintColor: palette.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: textTheme.titleLarge,
      contentTextStyle: textTheme.bodyMedium?.copyWith(color: palette.muted),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: palette.ink,
      contentTextStyle: TextStyle(
        fontFamily: family,
        color: palette.paper,
        fontWeight: FontWeight.w600,
        fontSize: 14,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      insetPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
    ),
    dividerTheme: DividerThemeData(color: palette.rule, thickness: 1, space: 1),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: palette.paper2,
      surfaceTintColor: palette.transparent,
      headerBackgroundColor: palette.paper2,
      headerForegroundColor: palette.ink,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: palette.card,
      surfaceTintColor: palette.transparent,
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: palette.blue,
      linearTrackColor: palette.paper3,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: palette.blue,
      selectionColor: palette.pear.withAlpha(120),
      selectionHandleColor: palette.blue,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: palette.ink,
        borderRadius: BorderRadius.circular(10),
      ),
      textStyle: TextStyle(
        fontFamily: family,
        color: palette.paper,
        fontWeight: FontWeight.w500,
        fontSize: 12.5,
      ),
    ),
  );
}
