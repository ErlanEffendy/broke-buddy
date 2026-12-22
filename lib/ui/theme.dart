import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'hum_tokens.dart';

export 'hum_tokens.dart';

ThemeData buildAppTheme() {
  const family = 'Chillax';

  const scheme = ColorScheme.light(
    primary: AppColors.pear,
    onPrimary: AppColors.ink,
    primaryContainer: AppColors.pear,
    onPrimaryContainer: AppColors.ink,
    secondary: AppColors.blue,
    onSecondary: AppColors.card,
    secondaryContainer: AppColors.sugar,
    onSecondaryContainer: AppColors.ink,
    tertiary: AppColors.mintDeep,
    onTertiary: AppColors.card,
    tertiaryContainer: AppColors.mintSoft,
    onTertiaryContainer: AppColors.ink,
    error: AppColors.danger,
    onError: AppColors.card,
    errorContainer: AppColors.dangerSoft,
    onErrorContainer: AppColors.ink,
    surface: AppColors.card,
    onSurface: AppColors.ink,
    onSurfaceVariant: AppColors.muted,
    outline: AppColors.muted,
    outlineVariant: AppColors.rule,
    shadow: AppColors.ink,
    scrim: AppColors.ink,
    inverseSurface: AppColors.ink,
    onInverseSurface: AppColors.paper,
    inversePrimary: AppColors.pear,
    surfaceTint: AppColors.transparent,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    fontFamily: family,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.transparent,
    splashFactory: NoSplash.splashFactory,
    highlightColor: AppColors.ink.withAlpha(12),
    hoverColor: AppColors.ink.withAlpha(10),
    focusColor: AppColors.focus.withAlpha(26),
    dividerColor: AppColors.rule,
  );

  final textTheme = base.textTheme
      .apply(
        fontFamily: family,
        bodyColor: AppColors.ink,
        displayColor: AppColors.ink,
      )
      .copyWith(
        displaySmall: const TextStyle(
          fontFamily: family,
          fontWeight: FontWeight.w600,
          fontSize: 34,
          height: 1.06,
          letterSpacing: -0.8,
          color: AppColors.ink,
        ),
        headlineMedium: const TextStyle(
          fontFamily: family,
          fontWeight: FontWeight.w600,
          fontSize: 28,
          height: 1.1,
          letterSpacing: -0.6,
          color: AppColors.ink,
        ),
        headlineSmall: const TextStyle(
          fontFamily: family,
          fontWeight: FontWeight.w600,
          fontSize: 24,
          height: 1.15,
          letterSpacing: -0.4,
          color: AppColors.ink,
        ),
        titleLarge: const TextStyle(
          fontFamily: family,
          fontWeight: FontWeight.w600,
          fontSize: 21,
          height: 1.2,
          letterSpacing: -0.3,
          color: AppColors.ink,
        ),
        titleMedium: const TextStyle(
          fontFamily: family,
          fontWeight: FontWeight.w600,
          fontSize: 17,
          height: 1.25,
          letterSpacing: -0.2,
          color: AppColors.ink,
        ),
        titleSmall: const TextStyle(
          fontFamily: family,
          fontWeight: FontWeight.w600,
          fontSize: 15,
          height: 1.3,
          color: AppColors.ink,
        ),
        bodyLarge: const TextStyle(
          fontFamily: family,
          fontWeight: FontWeight.w500,
          fontSize: 16,
          height: 1.5,
          color: AppColors.ink,
        ),
        bodyMedium: const TextStyle(
          fontFamily: family,
          fontWeight: FontWeight.w500,
          fontSize: 15,
          height: 1.45,
          color: AppColors.ink,
        ),
        bodySmall: const TextStyle(
          fontFamily: family,
          fontWeight: FontWeight.w500,
          fontSize: 13,
          height: 1.4,
          color: AppColors.muted,
        ),
        labelLarge: const TextStyle(
          fontFamily: family,
          fontWeight: FontWeight.w600,
          fontSize: 14.5,
          height: 1.2,
          color: AppColors.ink,
        ),
        labelMedium: const TextStyle(
          fontFamily: family,
          fontWeight: FontWeight.w600,
          fontSize: 13,
          height: 1.2,
          color: AppColors.muted,
        ),
        labelSmall: const TextStyle(
          fontFamily: family,
          fontWeight: FontWeight.w600,
          fontSize: 12,
          height: 1.2,
          color: AppColors.muted,
        ),
      );

  return base.copyWith(
    textTheme: textTheme,
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.transparent,
      surfaceTintColor: AppColors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: AppColors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: AppColors.paper,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
    ),
    cardTheme: CardThemeData(
      color: AppColors.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.card,
      hintStyle: const TextStyle(
        color: AppColors.muted,
        fontWeight: FontWeight.w500,
      ),
      labelStyle: const TextStyle(
        color: AppColors.muted,
        fontWeight: FontWeight.w500,
      ),
      helperStyle: const TextStyle(
        color: AppColors.muted,
        fontWeight: FontWeight.w500,
        fontSize: 12.5,
        height: 1.35,
      ),
      errorStyle: const TextStyle(
        color: AppColors.danger,
        fontWeight: FontWeight.w500,
        fontSize: 12.5,
      ),
      prefixStyle: const TextStyle(
        color: AppColors.muted,
        fontWeight: FontWeight.w600,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.muted, width: 1.2),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.muted, width: 1.2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.focus, width: 2.2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.danger, width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.danger, width: 2.2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        backgroundColor: const WidgetStatePropertyAll(AppColors.pear),
        foregroundColor: const WidgetStatePropertyAll(AppColors.ink),
        overlayColor: WidgetStatePropertyAll(AppColors.ink.withAlpha(22)),
        minimumSize: const WidgetStatePropertyAll(Size(64, 50)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        ),
        elevation: const WidgetStatePropertyAll(0),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        textStyle: const WidgetStatePropertyAll(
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
        backgroundColor: const WidgetStatePropertyAll(AppColors.card),
        foregroundColor: const WidgetStatePropertyAll(AppColors.ink),
        overlayColor: WidgetStatePropertyAll(AppColors.ink.withAlpha(14)),
        minimumSize: const WidgetStatePropertyAll(Size(64, 50)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        ),
        side: const WidgetStatePropertyAll(
          BorderSide(color: AppColors.edge, width: 1.2),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        textStyle: const WidgetStatePropertyAll(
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
        foregroundColor: const WidgetStatePropertyAll(AppColors.blue),
        overlayColor: WidgetStatePropertyAll(AppColors.blue.withAlpha(20)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        textStyle: const WidgetStatePropertyAll(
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
        foregroundColor: const WidgetStatePropertyAll(AppColors.ink),
        overlayColor: WidgetStatePropertyAll(AppColors.ink.withAlpha(18)),
        shape: const WidgetStatePropertyAll(CircleBorder()),
      ),
    ),
    iconTheme: const IconThemeData(color: AppColors.ink, size: 22),
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.card,
      selectedColor: AppColors.ink,
      secondarySelectedColor: AppColors.ink,
      disabledColor: AppColors.paper3,
      checkmarkColor: AppColors.paper,
      side: const BorderSide(color: AppColors.edge),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      labelStyle: const TextStyle(
        fontFamily: family,
        color: AppColors.ink,
        fontWeight: FontWeight.w600,
        fontSize: 13.5,
      ),
      secondaryLabelStyle: const TextStyle(
        fontFamily: family,
        color: AppColors.paper,
        fontWeight: FontWeight.w600,
        fontSize: 13.5,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.transparent,
      elevation: 0,
      height: 68,
      indicatorColor: AppColors.ink,
      surfaceTintColor: AppColors.transparent,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontFamily: family,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: selected ? AppColors.ink : AppColors.muted,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          size: 22,
          color: selected ? AppColors.paper : AppColors.muted,
        );
      }),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.transparent,
      surfaceTintColor: AppColors.transparent,
      modalBackgroundColor: AppColors.transparent,
      elevation: 0,
      modalElevation: 0,
      shape: RoundedRectangleBorder(),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.card,
      surfaceTintColor: AppColors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: textTheme.titleLarge,
      contentTextStyle: textTheme.bodyMedium?.copyWith(color: AppColors.muted),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.ink,
      contentTextStyle: const TextStyle(
        fontFamily: family,
        color: AppColors.paper,
        fontWeight: FontWeight.w600,
        fontSize: 14,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      insetPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
    ),
    dividerTheme: const DividerThemeData(
      color: AppColors.rule,
      thickness: 1,
      space: 1,
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: AppColors.paper2,
      surfaceTintColor: AppColors.transparent,
      headerBackgroundColor: AppColors.paper2,
      headerForegroundColor: AppColors.ink,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: AppColors.card,
      surfaceTintColor: AppColors.transparent,
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AppColors.blue,
      linearTrackColor: AppColors.paper3,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: AppColors.blue,
      selectionColor: AppColors.pear.withAlpha(120),
      selectionHandleColor: AppColors.blue,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(10),
      ),
      textStyle: const TextStyle(
        fontFamily: family,
        color: AppColors.paper,
        fontWeight: FontWeight.w500,
        fontSize: 12.5,
      ),
    ),
  );
}
