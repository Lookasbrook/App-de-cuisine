import 'package:flutter/material.dart';

const _leaf = Color(0xFF1E5B45);
const _mango = Color(0xFFF0A030);
const _chili = Color(0xFFB3372B);
const _ink = Color(0xFF17211D);

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: _leaf).copyWith(
    primary: _leaf,
    secondary: _mango,
    onSecondary: _ink,
    error: _chili,
    surface: Colors.white,
    onSurface: _ink,
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: const Color(0xFFF3F6F4),
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFFF3F6F4),
      foregroundColor: _ink,
      centerTitle: false,
      titleTextStyle: TextStyle(color: _ink, fontSize: 22, fontWeight: FontWeight.w700),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}
