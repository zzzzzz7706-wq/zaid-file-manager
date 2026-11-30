import 'package:flutter/material.dart';

enum AppThemePreset {
  esClassic,
  winter,
  summer,
  autumn,
  spring,
  starryNight,
}

class ThemePresetMeta {
  final AppThemePreset preset;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color primary;
  final Color secondary;
  final Color folderColor;
  final List<Color> bgGradient;
  final bool isDark;

  const ThemePresetMeta({
    required this.preset,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.primary,
    required this.secondary,
    required this.folderColor,
    required this.bgGradient,
    required this.isDark,
  });
}

class AppTheme {
  static const String fontFamily = 'ArabicUI';
  static const Color esBlue = Color(0xFF1B74E4);
  static const Color esFolderBlue = Color(0xFF4C9AFF);

  static const List<ThemePresetMeta> presets = [
    ThemePresetMeta(
      preset: AppThemePreset.esClassic,
      title: 'الكلاسيكي',
      subtitle: 'تصميم ES الأزرق الواضح والحاد',
      icon: Icons.folder_copy_rounded,
      primary: Color(0xFF1B74E4),
      secondary: Color(0xFF2196F3),
      folderColor: Color(0xFF4C9AFF),
      bgGradient: [Color(0xFFEEF3FA), Color(0xFFFFFFFF)],
      isDark: false,
    ),
    ThemePresetMeta(
      preset: AppThemePreset.winter,
      title: 'ثيم الشتاء',
      subtitle: 'أجواء ثلجية غنية وندف ثلج واضحة',
      icon: Icons.ac_unit_rounded,
      primary: Color(0xFF0D47A1),
      secondary: Color(0xFF1976D2),
      folderColor: Color(0xFF0288D1),
      bgGradient: [Color(0xFFB3E5FC), Color(0xFFE1F5FE), Color(0xFF90CAF9)],
      isDark: false,
    ),
    ThemePresetMeta(
      preset: AppThemePreset.summer,
      title: 'ثيم الصيف',
      subtitle: 'شمس ساطعة وأمواج بحر فيروزية',
      icon: Icons.wb_sunny_rounded,
      primary: Color(0xFF006978),
      secondary: Color(0xFFFF8F00),
      folderColor: Color(0xFF00897B),
      bgGradient: [Color(0xFFFFE082), Color(0xFF80DEEA), Color(0xFFB2EBF2)],
      isDark: false,
    ),
    ThemePresetMeta(
      preset: AppThemePreset.autumn,
      title: 'ثيم الخريف',
      subtitle: 'أوراق خريف دافئة وألوان غروب غنية',
      icon: Icons.eco_rounded,
      primary: Color(0xFFBF360C),
      secondary: Color(0xFFFF6F00),
      folderColor: Color(0xFFE65100),
      bgGradient: [Color(0xFFFFCC80), Color(0xFFFFAB91), Color(0xFFFFE0B2)],
      isDark: false,
    ),
    ThemePresetMeta(
      preset: AppThemePreset.spring,
      title: 'ثيم الربيع',
      subtitle: 'خضرة زاهية وأزهار ربيع مشرقة',
      icon: Icons.local_florist_rounded,
      primary: Color(0xFF1B5E20),
      secondary: Color(0xFFD81B60),
      folderColor: Color(0xFF2E7D32),
      bgGradient: [Color(0xFFA5D6A7), Color(0xFFF8BBD0), Color(0xFFC8E6C9)],
      isDark: false,
    ),
    ThemePresetMeta(
      preset: AppThemePreset.starryNight,
      title: 'الليلي أموليد',
      subtitle: 'سماء ليلية عميقة ونجوم لامعة',
      icon: Icons.nights_stay_rounded,
      primary: Color(0xFF2979FF),
      secondary: Color(0xFF00E5FF),
      folderColor: Color(0xFF4FC3F7),
      bgGradient: [Color(0xFF050811), Color(0xFF0D1B3E), Color(0xFF070B16)],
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
      const card = Color(0xFF131D31);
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
        scaffoldBackgroundColor: meta.bgGradient.first,
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF0B1325),
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: false,
          iconTheme: IconThemeData(color: Colors.white),
          titleTextStyle: TextStyle(
            fontFamily: fontFamily,
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
        cardTheme: CardThemeData(
          color: card.withValues(alpha: 0.90),
          elevation: 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: meta.secondary.withValues(alpha: 0.22)),
          ),
          margin: EdgeInsets.zero,
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: card,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        dividerTheme: DividerThemeData(
          color: Colors.white.withValues(alpha: 0.10),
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
      scaffoldBackgroundColor: meta.bgGradient.first,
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
          fontWeight: FontWeight.bold,
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white.withValues(alpha: 0.93),
        elevation: 1.5,
        shadowColor: meta.primary.withValues(alpha: 0.14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: meta.primary.withValues(alpha: 0.14)),
        ),
        margin: EdgeInsets.zero,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      dividerTheme: DividerThemeData(
        color: Colors.grey.shade300,
        thickness: 0.8,
        space: 1,
      ),
    );
  }
}
