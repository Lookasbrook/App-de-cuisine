import 'package:flutter/material.dart';

/// The design system. See DESIGN.md: light theme, one green, mango only for what is urgent.
abstract final class Palette {
  /// Borders that carry state (checkboxes, owned/not-owned rings): 3:1 or more on every surface.
  static const control = Color(0xFF76847E);
  static const leaf = Color(0xFF1E5B45);
  static const leafDeep = Color(0xFF123D2E);
  static const leafSoft = Color(0xFFDCEBE3);
  static const mango = Color(0xFFF0A030);
  static const mangoSoft = Color(0xFFFCEBCB);
  static const mangoInk = Color(0xFF7A4600);
  static const chili = Color(0xFFB3372B);
  static const ink = Color(0xFF17211D);
  static const muted = Color(0xFF56645E);
  static const line = Color(0xFFDDE4DF);
  static const ground = Color(0xFFF4F6F3);
  static const sunken = Color(0xFFEAEFEB);
  static const card = Colors.white;
}

abstract final class Fonts {
  static const display = 'Bricolage';
  static const text = 'DMSans';
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: Palette.leaf).copyWith(
    primary: Palette.leaf,
    onPrimary: Colors.white,
    primaryContainer: Palette.leafSoft,
    onPrimaryContainer: Palette.leafDeep,
    secondary: Palette.mango,
    onSecondary: Palette.ink,
    secondaryContainer: Palette.mangoSoft,
    onSecondaryContainer: Palette.mangoInk,
    error: Palette.chili,
    surface: Palette.card,
    onSurface: Palette.ink,
    onSurfaceVariant: Palette.muted,
    outline: const Color(0xFFB9C4BE),
    outlineVariant: Palette.line,
    surfaceContainerLowest: Palette.card,
    surfaceContainerLow: Palette.ground,
    surfaceContainer: Palette.sunken,
    surfaceContainerHigh: Palette.sunken,
  );

  TextStyle display(double size, FontWeight weight, {double height = 1.12, double spacing = -0.4}) => TextStyle(
    fontFamily: Fonts.display,
    fontSize: size,
    fontWeight: weight,
    height: height,
    letterSpacing: spacing,
    color: Palette.ink,
  );
  TextStyle text(double size, FontWeight weight, {double height = 1.45, Color color = Palette.ink}) =>
      TextStyle(fontFamily: Fonts.text, fontSize: size, fontWeight: weight, height: height, color: color);

  final textTheme = TextTheme(
    displaySmall: display(36, FontWeight.w800, height: 1.05, spacing: -0.8),
    headlineMedium: display(28, FontWeight.w800, spacing: -0.6),
    headlineSmall: display(24, FontWeight.w700),
    titleLarge: display(20, FontWeight.w700, height: 1.2, spacing: -0.2),
    titleMedium: text(16, FontWeight.w600, height: 1.3),
    titleSmall: text(14, FontWeight.w600, height: 1.3),
    bodyLarge: text(16, FontWeight.w400, height: 1.5),
    bodyMedium: text(15, FontWeight.w400),
    bodySmall: text(13, FontWeight.w400, color: Palette.muted),
    labelLarge: text(15, FontWeight.w600, height: 1.2),
    labelMedium: text(13, FontWeight.w600, height: 1.2),
    labelSmall: text(12, FontWeight.w600, height: 1.2, color: Palette.muted),
  );

  final rounded = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  const buttonText = TextStyle(fontFamily: Fonts.text, fontSize: 16, fontWeight: FontWeight.w600);

  return ThemeData(
    colorScheme: scheme,
    fontFamily: Fonts.text,
    textTheme: textTheme,
    scaffoldBackgroundColor: Palette.ground,
    visualDensity: VisualDensity.standard,
    // Same 48 pt hit area on the web interface as on phones (Flutter shrinks it on desktop by default).
    materialTapTargetSize: MaterialTapTargetSize.padded,
    splashFactory: InkSparkle.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: Palette.ground,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      foregroundColor: Palette.ink,
      centerTitle: false,
      titleSpacing: 4,
      titleTextStyle: display(20, FontWeight.w700, height: 1.2, spacing: -0.2),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: Palette.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Palette.line),
      ),
    ),
    dividerTheme: const DividerThemeData(color: Palette.line, thickness: 1, space: 1),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 54),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: rounded,
        textStyle: buttonText,
        disabledBackgroundColor: Palette.line,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 54),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: rounded,
        foregroundColor: Palette.leaf,
        side: const BorderSide(color: Palette.line, width: 1.5),
        backgroundColor: Palette.card,
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(48, 48), textStyle: buttonText),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Palette.card,
      selectedColor: Palette.leafSoft,
      checkmarkColor: Palette.leafDeep,
      side: const BorderSide(color: Palette.line, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      labelStyle: text(14, FontWeight.w600, height: 1.2),
      // Answer chips are the main input of the setup assistant: 44 pt tall to the eye, not only to the finger.
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      side: const BorderSide(color: Palette.control, width: 1.8),
    ),
    listTileTheme: ListTileThemeData(
      titleTextStyle: text(16, FontWeight.w500, height: 1.3),
      subtitleTextStyle: text(14, FontWeight.w400, height: 1.35, color: Palette.muted),
      iconColor: Palette.leaf,
      minVerticalPadding: 12,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Palette.card,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Palette.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Palette.line, width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Palette.leaf, width: 2),
      ),
      labelStyle: text(15, FontWeight.w400, color: Palette.muted),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: Palette.leaf, linearTrackColor: Palette.line),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Palette.ink,
      contentTextStyle: text(15, FontWeight.w500, color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Palette.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Palette.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titleTextStyle: display(20, FontWeight.w700, height: 1.2, spacing: -0.2),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: FadeForwardsPageTransitionsBuilder()},
    ),
  );
}
