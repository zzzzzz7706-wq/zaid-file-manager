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
  static const Color esBlue = Color(0xFF3385FF);
  static const Color esFolderBlue = Color(0xFF56A0FF);

  static const List<ThemePresetMeta> presets = [
    ThemePresetMeta(
      preset: AppThemePreset.esClassic,
      title: 'الكلاسيكي',
      subtitle: 'تصميم ES الأزرق النظيف والواضح',
      icon: Icons.folder_copy_rounded,
      primary: Color(0xFF3385FF),
      secondary: Color(0xFF56A0FF),
      folderColor: Color(0xFF56A0FF),
      bgGradient: [Color(0xFFF2F5FA), Color(0xFFFFFFFF)],
      isDark: false,
    ),
    ThemePresetMeta(
      preset: AppThemePreset.winter,
      title: 'ثيم الشتاء',
      subtitle: 'أجواء ثلجية باردة وندف ثلج ناعمة',
      icon: Icons.ac_unit_rounded,
      primary: Color(0xFF1565C0),
      secondary: Color(0xFF42A5F5),
      folderColor: Color(0xFF29B6F6),
      bgGradient: [Color(0xFFE3F2FD), Color(0xFFF1F8FF), Color(0xFFDBEFFE)],
      isDark: false,
    ),
    ThemePresetMeta(
      preset: AppThemePreset.summer,
      title: 'ثيم الصيف',
      subtitle: 'إشراقة الشمس وأمواج البحر الصافية',
      icon: Icons.wb_sunny_rounded,
      primary: Color(0xFF00838F),
      secondary: Color(0xFFFFA000),
      folderColor: Color(0xFF26A69A),
      bgGradient: [Color(0xFFFFF8E1), Color(0xFFE0F7FA), Color(0xFFFFFDE7)],
      isDark: false,
    ),
    ThemePresetMeta(
      preset: AppThemePreset.autumn,
      title: 'ثيم الخريف',
      subtitle: 'أوراق الخريف الدافئة وألوان الغروب',
      icon: Icons.eco_rounded,
      primary: Color(0xFFC64718),
      secondary: Color(0xFFFF8F00),
      folderColor: Color(0xFFEF6C00),
      bgGradient: [Color(0xFFFFF3E0), Color(0xFFFFE8CC), Color(0xFFFFF8F0)],
      isDark: false,
    ),
    ThemePresetMeta(
      preset: AppThemePreset.spring,
      title: 'ثيم الربيع',
      subtitle: 'أزهار الربيع والخضرة المشرقة',
      icon: Icons.local_florist_rounded,
      primary: Color(0xFF2E7D32),
      secondary: Color(0xFFEC407A),
      folderColor: Color(0xFF43A047),
      bgGradient: [Color(0xFFE8F5E9), Color(0xFFFCE4EC), Color(0xFFF3FAF4)],
      isDark: false,
    ),
    ThemePresetMeta(
      preset: AppThemePreset.starryNight,
      title: 'الليلي أموليد',
      subtitle: 'سماء مرصعة بالنجوم ومريحة للعين',
      icon: Icons.nights_stay_rounded,
      primary: Color(0xFF4C9AFF),
      secondary: Color(0xFF00BCD4),
      folderColor: Color(0xFF56A0FF),
      bgGradient: [Color(0xFF070B14), Color(0xFF0F172A), Color(0xFF090E1A)],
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
      const card = Color(0xFF151C2B);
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
          backgroundColor: Color(0xFF0E1525),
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
          color: card.withValues(alpha: 0.92),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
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
        color: Colors.white.withValues(alpha: 0.92),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: meta.primary.withValues(alpha: 0.08)),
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
