import 'package:flutter/material.dart';

enum AppThemePreset {
  esClassic,
  midnightDark,
  amoledBlack,
  emeraldLight,
  royalPurple,
  goldLuxury,
}

class ThemePresetMeta {
  final AppThemePreset preset;
  final String title;
  final String subtitle;
  final Color primary;
  final Color previewBg;
  final bool isDark;

  const ThemePresetMeta({
    required this.preset,
    required this.title,
    required this.subtitle,
    required this.primary,
    required this.previewBg,
    required this.isDark,
  });
}

class AppTheme {
  static const String fontFamily = 'AlMohanad';
  static const Color esBlue = Color(0xFF3385FF);
  static const Color esFolderBlue = Color(0xFF56A0FF);
  static const Color esLightBg = Color(0xFFF2F4F8);

  static const List<ThemePresetMeta> presets = [
    ThemePresetMeta(
      preset: AppThemePreset.esClassic,
      title: 'الأزرق الكلاسيكي',
      subtitle: 'تصميم ES الأصلي الواضح والمشرق',
      primary: Color(0xFF3385FF),
      previewBg: Color(0xFFF2F4F8),
      isDark: false,
    ),
    ThemePresetMeta(
      preset: AppThemePreset.midnightDark,
      title: 'الليلي الاحترافي',
      subtitle: 'مريح للعين بتباين عالٍ وأنيق',
      primary: Color(0xFF4C9AFF),
      previewBg: Color(0xFF10151E),
      isDark: true,
    ),
    ThemePresetMeta(
      preset: AppThemePreset.amoledBlack,
      title: 'أموليد الأسود',
      subtitle: 'أسود نقي موفر للبطارية بلمسة سماوية',
      primary: Color(0xFF00BCD4),
      previewBg: Color(0xFF000000),
      isDark: true,
    ),
    ThemePresetMeta(
      preset: AppThemePreset.emeraldLight,
      title: 'الزمردي المشرق',
      subtitle: 'أخضر زمردي هادئ ونظيف',
      primary: Color(0xFF00897B),
      previewBg: Color(0xFFF1F7F6),
      isDark: false,
    ),
    ThemePresetMeta(
      preset: AppThemePreset.royalPurple,
      title: 'البنفسجي الملكي',
      subtitle: 'ثيم عصري بألوان بنفسجية جذابة',
      primary: Color(0xFF6C47FF),
      previewBg: Color(0xFFF4F2FA),
      isDark: false,
    ),
    ThemePresetMeta(
      preset: AppThemePreset.goldLuxury,
      title: 'الذهبي الفاخر',
      subtitle: 'داكن فاخر بلمسات ذهبية مميزة',
      primary: Color(0xFFDAA520),
      previewBg: Color(0xFF141210),
      isDark: true,
    ),
  ];

  static ThemePresetMeta metaOf(AppThemePreset preset) {
    return presets.firstWhere((e) => e.preset == preset,
        orElse: () => presets.first);
  }

  static ThemeData fromPreset(AppThemePreset preset) {
    final meta = metaOf(preset);
    if (meta.isDark) {
      final isAmoled = preset == AppThemePreset.amoledBlack;
      final isGold = preset == AppThemePreset.goldLuxury;
      final bg = isAmoled
          ? Colors.black
          : isGold
              ? const Color(0xFF12100E)
              : const Color(0xFF10151E);
      final card = isAmoled
          ? const Color(0xFF111418)
          : isGold
              ? const Color(0xFF1D1915)
              : const Color(0xFF1A212E);
      final appBarBg = isAmoled
          ? const Color(0xFF0C1016)
          : isGold
              ? const Color(0xFF231D15)
              : const Color(0xFF182233);

      final scheme = ColorScheme.fromSeed(
        seedColor: meta.primary,
        primary: meta.primary,
        brightness: Brightness.dark,
        surface: card,
      );

      return ThemeData(
        useMaterial3: true,
        fontFamily: fontFamily,
        colorScheme: scheme,
        scaffoldBackgroundColor: bg,
        appBarTheme: AppBarTheme(
          backgroundColor: appBarBg,
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: false,
          iconTheme: const IconThemeData(color: Colors.white),
          titleTextStyle: const TextStyle(
            fontFamily: fontFamily,
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.w600,
          ),
        ),
        cardTheme: CardThemeData(
          color: card,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: Colors.white.withValues(alpha: 0.06)),
          ),
          margin: EdgeInsets.zero,
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: card,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        dividerTheme: DividerThemeData(
          color: Colors.white.withValues(alpha: 0.08),
          thickness: 0.8,
          space: 1,
        ),
      );
    }

    final scheme = ColorScheme.fromSeed(
      seedColor: meta.primary,
      primary: meta.primary,
      brightness: Brightness.light,
      surface: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: fontFamily,
      colorScheme: scheme,
      scaffoldBackgroundColor: meta.previewBg,
      appBarTheme: AppBarTheme(
        backgroundColor: meta.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        iconTheme: const IconThemeData(color: Colors.white),
        titleTextStyle: const TextStyle(
          fontFamily: fontFamily,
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
}
