import 'package:flutter/material.dart';

class AppTheme {
  static const Color esBlue = Color(0xFF3385FF);
  static const Color esFolderBlue = Color(0xFF56A0FF);
  static const Color esLightBg = Color(0xFFF2F4F8);
  static const Color esDarkBg = Color(0xFF101318);
  static const Color esDarkCard = Color(0xFF1B2028);

  static const List<Color> accentChoices = [
    Color(0xFF3385FF), // ES Blue (default)
    Color(0xFF009688), // Teal
    Color(0xFF673AB7), // Deep Purple
    Color(0xFFE91E63), // Pink
    Color(0xFFFF6D00), // Deep Orange
    Color(0xFF2E7D32), // Forest Green
  ];

  static ThemeData light(Color seedColor) {
    final scheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      primary: seedColor,
      brightness: Brightness.light,
      surface: Colors.white,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: esLightBg,
      appBarTheme: AppBarTheme(
        backgroundColor: seedColor,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        iconTheme: const IconThemeData(color: Colors.white),
        titleTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        margin: EdgeInsets.zero,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      dividerTheme: DividerThemeData(
        color: Colors.grey.shade200,
        thickness: 0.8,
        space: 1,
      ),
    );
  }

  static ThemeData dark(Color seedColor) {
    final scheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      primary: seedColor,
      brightness: Brightness.dark,
      surface: esDarkCard,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: esDarkBg,
      appBarTheme: AppBarTheme(
        backgroundColor: const Color(0xFF1A2230),
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        iconTheme: const IconThemeData(color: Colors.white),
        titleTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
      ),
      cardTheme: CardThemeData(
        color: esDarkCard,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        margin: EdgeInsets.zero,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: esDarkCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      dividerTheme: DividerThemeData(
        color: Colors.white.withValues(alpha: 0.08),
        thickness: 0.8,
        space: 1,
      ),
    );
  }
}
