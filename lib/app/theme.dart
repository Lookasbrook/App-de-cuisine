import 'package:flutter/material.dart';

/// The design system (see DESIGN.md): one green, mango only for what is urgent, red only for errors and expired food.
/// Two sets of values, light and dark; screens read them with `context.palette`, never as constants.
@immutable
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.leaf,
    required this.onLeaf,
    required this.leafDeep,
    required this.leafSoft,
    required this.hero,
    required this.onHero,
    required this.heroSub,
    required this.mango,
    required this.onMango,
    required this.mangoSoft,
    required this.mangoInk,
    required this.chili,
    required this.chiliSoft,
    required this.ink,
    required this.muted,
    required this.control,
    required this.line,
    required this.ground,
    required this.sunken,
    required this.card,
    required this.zoneTints,
    required this.zoneInks,
  });

  /// Brand green: filled buttons, links, icons. Text on it uses [onLeaf].
  final Color leaf;
  final Color onLeaf;

  /// Text and icons on [leafSoft].
  final Color leafDeep;
  final Color leafSoft;

  /// The home hero block and its text.
  final Color hero;
  final Color onHero;
  final Color heroSub;

  /// Mango: the one action that matters most, and what is urgent. Text on it uses [onMango].
  final Color mango;
  final Color onMango;
  final Color mangoSoft;
  final Color mangoInk;

  /// Errors and expired food; [chiliSoft] is the background of an alert pill.
  final Color chili;
  final Color chiliSoft;
  final Color ink;
  final Color muted;

  /// Borders that carry state (checkboxes, owned/not-owned rings): 3:1 or more on every surface.
  final Color control;
  final Color line;
  final Color ground;
  final Color sunken;
  final Color card;

  /// Fridge, freezer, pantry, spices, in that order.
  final List<Color> zoneTints;
  final List<Color> zoneInks;

  static const light = Palette(
    leaf: Color(0xFF1E5B45),
    onLeaf: Colors.white,
    leafDeep: Color(0xFF123D2E),
    leafSoft: Color(0xFFDCEBE3),
    hero: Color(0xFF1E5B45),
    onHero: Colors.white,
    heroSub: Color(0xFFD5E6DD),
    mango: Color(0xFFF0A030),
    onMango: Color(0xFF17211D),
    mangoSoft: Color(0xFFFCEBCB),
    mangoInk: Color(0xFF7A4600),
    chili: Color(0xFFB3372B),
    chiliSoft: Color(0xFFF8DEDA),
    ink: Color(0xFF17211D),
    muted: Color(0xFF56645E),
    control: Color(0xFF76847E),
    line: Color(0xFFDDE4DF),
    ground: Color(0xFFF4F6F3),
    sunken: Color(0xFFEAEFEB),
    card: Colors.white,
    zoneTints: [Color(0xFFDDEBF2), Color(0xFFE3E6F5), Color(0xFFF3E9D8), Color(0xFFF6E1D9)],
    zoneInks: [Color(0xFF1F4E66), Color(0xFF33407A), Color(0xFF6B4A12), Color(0xFF7D3420)],
  );

  /// Night kitchen: a green-black ground, off-white text, the green lightened so it still reads as a link.
  static const dark = Palette(
    leaf: Color(0xFF7FC8A6),
    onLeaf: Color(0xFF0B2A1F),
    leafDeep: Color(0xFFB2E0C9),
    leafSoft: Color(0xFF1E382D),
    hero: Color(0xFF173A2D),
    onHero: Color(0xFFEFF5F1),
    heroSub: Color(0xFFB9D3C6),
    mango: Color(0xFFF0A030),
    onMango: Color(0xFF17211D),
    mangoSoft: Color(0xFF3A2A12),
    mangoInk: Color(0xFFF4C67E),
    chili: Color(0xFFFF8F80),
    chiliSoft: Color(0xFF3F1F1A),
    ink: Color(0xFFE6ECE8),
    muted: Color(0xFFA4B2AB),
    control: Color(0xFF82918A),
    line: Color(0xFF2D3934),
    ground: Color(0xFF0E1412),
    sunken: Color(0xFF1E2723),
    card: Color(0xFF161E1B),
    zoneTints: [Color(0xFF17303D), Color(0xFF232849), Color(0xFF352A16), Color(0xFF3A221A)],
    zoneInks: [Color(0xFFA2D2EA), Color(0xFFBCC3F2), Color(0xFFE8CA92), Color(0xFFF2B29C)],
  );

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(Palette? other, double t) => t < 0.5 || other == null ? this : other;
}

extension PaletteOf on BuildContext {
  Palette get palette => Theme.of(this).extension<Palette>() ?? Palette.light;
}

abstract final class Fonts {
  static const display = 'Bricolage';
  static const text = 'DMSans';
}

ThemeData buildTheme([Brightness brightness = Brightness.light]) {
  final p = brightness == Brightness.dark ? Palette.dark : Palette.light;
  final scheme = ColorScheme.fromSeed(seedColor: Palette.light.leaf, brightness: brightness).copyWith(
    primary: p.leaf,
    onPrimary: p.onLeaf,
    primaryContainer: p.leafSoft,
    onPrimaryContainer: p.leafDeep,
    secondary: p.mango,
    onSecondary: p.ink,
    secondaryContainer: p.mangoSoft,
    onSecondaryContainer: p.mangoInk,
    error: p.chili,
    surface: p.card,
    onSurface: p.ink,
    onSurfaceVariant: p.muted,
    outline: p.control,
    outlineVariant: p.line,
    surfaceContainerLowest: p.card,
    surfaceContainerLow: p.ground,
    surfaceContainer: p.sunken,
    surfaceContainerHigh: p.sunken,
  );

  TextStyle display(double size, FontWeight weight, {double height = 1.12, double spacing = -0.4}) => TextStyle(
    fontFamily: Fonts.display,
    fontSize: size,
    fontWeight: weight,
    height: height,
    letterSpacing: spacing,
    color: p.ink,
  );
  TextStyle text(double size, FontWeight weight, {double height = 1.45, Color? color}) =>
      TextStyle(fontFamily: Fonts.text, fontSize: size, fontWeight: weight, height: height, color: color ?? p.ink);

  final textTheme = TextTheme(
    displaySmall: display(36, FontWeight.w800, height: 1.05, spacing: -0.8),
    headlineMedium: display(28, FontWeight.w800, spacing: -0.6),
    headlineSmall: display(24, FontWeight.w700),
    titleLarge: display(20, FontWeight.w700, height: 1.2, spacing: -0.2),
    titleMedium: text(16, FontWeight.w600, height: 1.3),
    titleSmall: text(14, FontWeight.w600, height: 1.3),
    bodyLarge: text(16, FontWeight.w400, height: 1.5),
    bodyMedium: text(15, FontWeight.w400),
    bodySmall: text(13, FontWeight.w400, color: p.muted),
    labelLarge: text(15, FontWeight.w600, height: 1.2),
    labelMedium: text(13, FontWeight.w600, height: 1.2),
    labelSmall: text(12, FontWeight.w600, height: 1.2, color: p.muted),
  );

  final rounded = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  const buttonText = TextStyle(fontFamily: Fonts.text, fontSize: 16, fontWeight: FontWeight.w600);

  return ThemeData(
    brightness: brightness,
    colorScheme: scheme,
    extensions: [p],
    fontFamily: Fonts.text,
    textTheme: textTheme,
    scaffoldBackgroundColor: p.ground,
    visualDensity: VisualDensity.standard,
    // Same 48 pt hit area on the web interface as on phones (Flutter shrinks it on desktop by default).
    materialTapTargetSize: MaterialTapTargetSize.padded,
    splashFactory: InkSparkle.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: p.ground,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      foregroundColor: p.ink,
      centerTitle: false,
      titleSpacing: 4,
      titleTextStyle: display(20, FontWeight.w700, height: 1.2, spacing: -0.2),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: p.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: p.line),
      ),
    ),
    dividerTheme: DividerThemeData(color: p.line, thickness: 1, space: 1),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 54),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: rounded,
        textStyle: buttonText,
        disabledBackgroundColor: p.line,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 54),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: rounded,
        foregroundColor: p.leaf,
        side: BorderSide(color: p.line, width: 1.5),
        backgroundColor: p.card,
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(48, 48), textStyle: buttonText),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: p.card,
      selectedColor: p.leafSoft,
      checkmarkColor: p.leafDeep,
      side: BorderSide(color: p.line, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      labelStyle: text(14, FontWeight.w600, height: 1.2),
      // Answer chips are the main input of the setup assistant: 44 pt tall to the eye, not only to the finger.
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      side: BorderSide(color: p.control, width: 1.8),
    ),
    listTileTheme: ListTileThemeData(
      titleTextStyle: text(16, FontWeight.w500, height: 1.3),
      subtitleTextStyle: text(14, FontWeight.w400, height: 1.35, color: p.muted),
      iconColor: p.leaf,
      minVerticalPadding: 12,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.card,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: p.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: p.line, width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: p.leaf, width: 2),
      ),
      labelStyle: text(15, FontWeight.w400, color: p.muted),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: p.leaf, linearTrackColor: p.line),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.ink,
      contentTextStyle: text(15, FontWeight.w500, color: p.ground),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.card,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titleTextStyle: display(20, FontWeight.w700, height: 1.2, spacing: -0.2),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: FadeForwardsPageTransitionsBuilder()},
    ),
  );
}
