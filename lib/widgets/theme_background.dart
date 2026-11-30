import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class ThemeBackground extends StatelessWidget {
  final AppThemePreset preset;
  final Widget child;
  final bool isBrowser;

  const ThemeBackground({
    super.key,
    required this.preset,
    required this.child,
    this.isBrowser = false,
  });

  @override
  Widget build(BuildContext context) {
    final meta = AppTheme.metaOf(preset);

    // Classic ES File Browser keeps pure crisp white for maximum file clarity
    if (preset == AppThemePreset.esClassic && isBrowser) {
      return Container(color: Colors.white, child: child);
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: meta.bgGradient,
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
            ),
            child: CustomPaint(
              painter: _SeasonalScenicPainter(
                preset: preset,
                primary: meta.primary,
                secondary: meta.secondary,
              ),
            ),
          ),
        ),
        // Subtle readability veil for browser screens so filenames stay super crisp
        if (isBrowser && preset != AppThemePreset.starryNight)
          IgnorePointer(
            child: Container(
              color: Colors.white.withValues(alpha: 0.48),
            ),
          ),
        child,
      ],
    );
  }
}

class _SeasonalScenicPainter extends CustomPainter {
  final AppThemePreset preset;
  final Color primary;
  final Color secondary;

  const _SeasonalScenicPainter({
    required this.preset,
    required this.primary,
    required this.secondary,
  });

  @override
  void paint(Canvas canvas, Size size) {
    switch (preset) {
      case AppThemePreset.esClassic:
        break;
      case AppThemePreset.winter:
        _paintWinter(canvas, size);
        break;
      case AppThemePreset.summer:
        _paintSummer(canvas, size);
        break;
      case AppThemePreset.autumn:
        _paintAutumn(canvas, size);
        break;
      case AppThemePreset.spring:
        _paintSpring(canvas, size);
        break;
      case AppThemePreset.starryNight:
        _paintStarryNight(canvas, size);
        break;
    }
  }

  void _paintWinter(Canvas canvas, Size size) {
    final glow = Paint()..color = const Color(0xFF90CAF9).withValues(alpha: 0.22);
    canvas.drawCircle(Offset(size.width * 0.15, size.height * 0.12), 110, glow);
    canvas.drawCircle(Offset(size.width * 0.88, size.height * 0.78), 140, glow);

    final flakePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.8)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;

    final centers = [
      Offset(size.width * 0.14, size.height * 0.18),
      Offset(size.width * 0.78, size.height * 0.14),
      Offset(size.width * 0.45, size.height * 0.32),
      Offset(size.width * 0.85, size.height * 0.48),
      Offset(size.width * 0.20, size.height * 0.65),
      Offset(size.width * 0.65, size.height * 0.76),
      Offset(size.width * 0.35, size.height * 0.88),
    ];
    final radii = [14.0, 18.0, 11.0, 16.0, 13.0, 20.0, 12.0];

    for (int i = 0; i < centers.length; i++) {
      _drawSnowflake(canvas, centers[i], radii[i], flakePaint);
    }

    // Soft snow hills at bottom
    final hillPaint = Paint()..color = Colors.white.withValues(alpha: 0.55);
    final hill = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, size.height * 0.90)
      ..quadraticBezierTo(
          size.width * 0.3, size.height * 0.84, size.width * 0.6, size.height * 0.91)
      ..quadraticBezierTo(
          size.width * 0.85, size.height * 0.96, size.width, size.height * 0.88)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(hill, hillPaint);
  }

  void _drawSnowflake(Canvas canvas, Offset c, double r, Paint paint) {
    for (int i = 0; i < 6; i++) {
      final angle = i * math.pi / 3;
      final end = Offset(c.dx + r * math.cos(angle), c.dy + r * math.sin(angle));
      canvas.drawLine(c, end, paint);
    }
  }

  void _paintSummer(Canvas canvas, Size size) {
    // Glowing sun top-left
    final sunCenter = Offset(size.width * 0.16, size.height * 0.12);
    canvas.drawCircle(
      sunCenter,
      95,
      Paint()..color = const Color(0xFFFFD54F).withValues(alpha: 0.18),
    );
    canvas.drawCircle(
      sunCenter,
      54,
      Paint()..color = const Color(0xFFFFCA28).withValues(alpha: 0.28),
    );
    canvas.drawCircle(
      sunCenter,
      28,
      Paint()..color = const Color(0xFFFFB300).withValues(alpha: 0.45),
    );

    // Gentle ocean waves at bottom
    final wave1 = Paint()..color = const Color(0xFF4DD0E1).withValues(alpha: 0.20);
    final p1 = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, size.height * 0.86)
      ..quadraticBezierTo(
          size.width * 0.25, size.height * 0.80, size.width * 0.52, size.height * 0.87)
      ..quadraticBezierTo(
          size.width * 0.78, size.height * 0.93, size.width, size.height * 0.84)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(p1, wave1);

    final wave2 = Paint()..color = const Color(0xFF00ACC1).withValues(alpha: 0.16);
    final p2 = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, size.height * 0.91)
      ..quadraticBezierTo(
          size.width * 0.35, size.height * 0.96, size.width * 0.68, size.height * 0.89)
      ..quadraticBezierTo(
          size.width * 0.88, size.height * 0.85, size.width, size.height * 0.92)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(p2, wave2);
  }

  void _paintAutumn(Canvas canvas, Size size) {
    final glow = Paint()..color = const Color(0xFFFFAB40).withValues(alpha: 0.18);
    canvas.drawCircle(Offset(size.width * 0.84, size.height * 0.14), 120, glow);

    final leaves = [
      (Offset(size.width * 0.15, size.height * 0.20), 18.0, 0.4, const Color(0xFFE65100)),
      (Offset(size.width * 0.80, size.height * 0.28), 22.0, -0.5, const Color(0xFFD84315)),
      (Offset(size.width * 0.32, size.height * 0.52), 16.0, 0.8, const Color(0xFFFB8C00)),
      (Offset(size.width * 0.76, size.height * 0.66), 20.0, -0.3, const Color(0xFFBF360C)),
      (Offset(size.width * 0.22, size.height * 0.82), 24.0, 0.2, const Color(0xFFF57C00)),
      (Offset(size.width * 0.62, size.height * 0.88), 18.0, -0.7, const Color(0xFFE64A19)),
    ];

    for (final leaf in leaves) {
      _drawLeaf(canvas, leaf.$1, leaf.$2, leaf.$3, leaf.$4.withValues(alpha: 0.24));
    }
  }

  void _drawLeaf(Canvas canvas, Offset center, double size, double angle, Color color) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    final path = Path()
      ..moveTo(0, -size)
      ..quadraticBezierTo(size * 0.85, -size * 0.2, 0, size)
      ..quadraticBezierTo(-size * 0.85, -size * 0.2, 0, -size);
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawLine(
      Offset(0, -size * 0.6),
      Offset(0, size * 1.15),
      Paint()
        ..color = color
        ..strokeWidth = 1.4,
    );
    canvas.restore();
  }

  void _paintSpring(Canvas canvas, Size size) {
    final glow = Paint()..color = const Color(0xFFA5D6A7).withValues(alpha: 0.22);
    canvas.drawCircle(Offset(size.width * 0.85, size.height * 0.16), 115, glow);
    canvas.drawCircle(Offset(size.width * 0.14, size.height * 0.82), 125,
        Paint()..color = const Color(0xFFF8BBD0).withValues(alpha: 0.24));

    final blossoms = [
      Offset(size.width * 0.18, size.height * 0.22),
      Offset(size.width * 0.78, size.height * 0.18),
      Offset(size.width * 0.50, size.height * 0.44),
      Offset(size.width * 0.82, size.height * 0.64),
      Offset(size.width * 0.22, size.height * 0.76),
      Offset(size.width * 0.60, size.height * 0.86),
    ];

    for (final b in blossoms) {
      _drawBlossom(canvas, b, 13);
    }
  }

  void _drawBlossom(Canvas canvas, Offset center, double r) {
    final petalPaint = Paint()..color = const Color(0xFFF06292).withValues(alpha: 0.24);
    for (int i = 0; i < 5; i++) {
      final angle = i * (2 * math.pi / 5);
      final p = Offset(
        center.dx + r * 0.65 * math.cos(angle),
        center.dy + r * 0.65 * math.sin(angle),
      );
      canvas.drawCircle(p, r * 0.5, petalPaint);
    }
    canvas.drawCircle(
      center,
      r * 0.28,
      Paint()..color = const Color(0xFFFFD54F).withValues(alpha: 0.5),
    );
  }

  void _paintStarryNight(Canvas canvas, Size size) {
    // Glowing crescent moon top-left
    final moonPos = Offset(size.width * 0.18, size.height * 0.13);
    canvas.drawCircle(
      moonPos,
      58,
      Paint()..color = const Color(0xFF4C9AFF).withValues(alpha: 0.10),
    );
    canvas.drawCircle(
      moonPos,
      22,
      Paint()..color = const Color(0xFFFFF59D).withValues(alpha: 0.35),
    );
    canvas.drawCircle(
      Offset(moonPos.dx + 8, moonPos.dy - 5),
      20,
      Paint()..color = const Color(0xFF0A101E),
    );

    // Subtle twinkling stars
    final starPaint = Paint()..color = Colors.white.withValues(alpha: 0.38);
    final stars = [
      Offset(size.width * 0.35, size.height * 0.08),
      Offset(size.width * 0.62, size.height * 0.12),
      Offset(size.width * 0.85, size.height * 0.09),
      Offset(size.width * 0.74, size.height * 0.26),
      Offset(size.width * 0.22, size.height * 0.34),
      Offset(size.width * 0.90, size.height * 0.44),
      Offset(size.width * 0.48, size.height * 0.58),
      Offset(size.width * 0.12, size.height * 0.68),
      Offset(size.width * 0.80, size.height * 0.78),
      Offset(size.width * 0.38, size.height * 0.88),
      Offset(size.width * 0.68, size.height * 0.92),
    ];
    for (int i = 0; i < stars.length; i++) {
      canvas.drawCircle(stars[i], i % 3 == 0 ? 2.2 : 1.3, starPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _SeasonalScenicPainter oldDelegate) {
    return oldDelegate.preset != preset;
  }
}
