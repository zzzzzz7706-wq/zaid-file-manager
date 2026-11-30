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

    // Classic ES File Browser keeps pure crisp white for razor-sharp file clarity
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
    final glow = Paint()..color = const Color(0xFF1976D2).withValues(alpha: 0.22);
    canvas.drawCircle(Offset(size.width * 0.14, size.height * 0.10), 110, glow);
    canvas.drawCircle(Offset(size.width * 0.88, size.height * 0.74), 140, glow);

    final flakePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.92)
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;

    final centers = [
      Offset(size.width * 0.14, size.height * 0.16),
      Offset(size.width * 0.80, size.height * 0.12),
      Offset(size.width * 0.45, size.height * 0.28),
      Offset(size.width * 0.86, size.height * 0.46),
      Offset(size.width * 0.18, size.height * 0.62),
      Offset(size.width * 0.66, size.height * 0.74),
      Offset(size.width * 0.34, size.height * 0.86),
    ];
    final radii = [16.0, 22.0, 13.0, 19.0, 15.0, 23.0, 14.0];

    for (int i = 0; i < centers.length; i++) {
      _drawSnowflake(canvas, centers[i], radii[i], flakePaint);
    }

    // Crisp snowy hills at bottom
    final hillBack = Paint()..color = const Color(0xFF64B5F6).withValues(alpha: 0.40);
    final hb = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, size.height * 0.86)
      ..quadraticBezierTo(
          size.width * 0.35, size.height * 0.79, size.width * 0.70, size.height * 0.88)
      ..quadraticBezierTo(
          size.width * 0.88, size.height * 0.92, size.width, size.height * 0.84)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(hb, hillBack);

    final hillFront = Paint()..color = Colors.white.withValues(alpha: 0.82);
    final hf = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, size.height * 0.91)
      ..quadraticBezierTo(
          size.width * 0.30, size.height * 0.85, size.width * 0.62, size.height * 0.92)
      ..quadraticBezierTo(
          size.width * 0.85, size.height * 0.96, size.width, size.height * 0.89)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(hf, hillFront);
  }

  void _drawSnowflake(Canvas canvas, Offset c, double r, Paint paint) {
    for (int i = 0; i < 6; i++) {
      final angle = i * math.pi / 3;
      final end = Offset(c.dx + r * math.cos(angle), c.dy + r * math.sin(angle));
      canvas.drawLine(c, end, paint);
    }
  }

  void _paintSummer(Canvas canvas, Size size) {
    // Vivid glowing sun top-left
    final sunCenter = Offset(size.width * 0.16, size.height * 0.11);
    canvas.drawCircle(
      sunCenter,
      95,
      Paint()..color = const Color(0xFFFFCA28).withValues(alpha: 0.30),
    );
    canvas.drawCircle(
      sunCenter,
      54,
      Paint()..color = const Color(0xFFFFB300).withValues(alpha: 0.50),
    );
    canvas.drawCircle(
      sunCenter,
      30,
      Paint()..color = const Color(0xFFFF8F00).withValues(alpha: 0.78),
    );

    // Rich turquoise ocean waves at bottom
    final wave1 = Paint()..color = const Color(0xFF00ACC1).withValues(alpha: 0.38);
    final p1 = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, size.height * 0.84)
      ..quadraticBezierTo(
          size.width * 0.25, size.height * 0.78, size.width * 0.52, size.height * 0.86)
      ..quadraticBezierTo(
          size.width * 0.78, size.height * 0.92, size.width, size.height * 0.83)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(p1, wave1);

    final wave2 = Paint()..color = const Color(0xFF00838F).withValues(alpha: 0.36);
    final p2 = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, size.height * 0.90)
      ..quadraticBezierTo(
          size.width * 0.35, size.height * 0.95, size.width * 0.68, size.height * 0.88)
      ..quadraticBezierTo(
          size.width * 0.88, size.height * 0.84, size.width, size.height * 0.91)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(p2, wave2);
  }

  void _paintAutumn(Canvas canvas, Size size) {
    final glow = Paint()..color = const Color(0xFFFF6D00).withValues(alpha: 0.24);
    canvas.drawCircle(Offset(size.width * 0.84, size.height * 0.12), 115, glow);

    final leaves = [
      (Offset(size.width * 0.14, size.height * 0.18), 22.0, 0.4, const Color(0xFFD84315)),
      (Offset(size.width * 0.80, size.height * 0.26), 26.0, -0.5, const Color(0xFFBF360C)),
      (Offset(size.width * 0.32, size.height * 0.50), 20.0, 0.8, const Color(0xFFE65100)),
      (Offset(size.width * 0.78, size.height * 0.64), 24.0, -0.3, const Color(0xFFC62828)),
      (Offset(size.width * 0.20, size.height * 0.80), 28.0, 0.2, const Color(0xFFEF6C00)),
      (Offset(size.width * 0.64, size.height * 0.86), 22.0, -0.7, const Color(0xFFD84315)),
    ];

    for (final leaf in leaves) {
      _drawLeaf(canvas, leaf.$1, leaf.$2, leaf.$3, leaf.$4.withValues(alpha: 0.42));
    }
  }

  void _drawLeaf(Canvas canvas, Offset center, double size, double angle, Color color) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    final path = Path()
      ..moveTo(0, -size)
      ..quadraticBezierTo(size * 0.9, -size * 0.2, 0, size)
      ..quadraticBezierTo(-size * 0.9, -size * 0.2, 0, -size);
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawLine(
      Offset(0, -size * 0.6),
      Offset(0, size * 1.15),
      Paint()
        ..color = color
        ..strokeWidth = 1.8,
    );
    canvas.restore();
  }

  void _paintSpring(Canvas canvas, Size size) {
    final glow = Paint()..color = const Color(0xFF43A047).withValues(alpha: 0.24);
    canvas.drawCircle(Offset(size.width * 0.85, size.height * 0.14), 115, glow);
    canvas.drawCircle(Offset(size.width * 0.14, size.height * 0.82), 125,
        Paint()..color = const Color(0xFFEC407A).withValues(alpha: 0.26));

    final blossoms = [
      Offset(size.width * 0.16, size.height * 0.20),
      Offset(size.width * 0.80, size.height * 0.16),
      Offset(size.width * 0.48, size.height * 0.42),
      Offset(size.width * 0.84, size.height * 0.62),
      Offset(size.width * 0.20, size.height * 0.74),
      Offset(size.width * 0.62, size.height * 0.86),
    ];

    for (final b in blossoms) {
      _drawBlossom(canvas, b, 16);
    }
  }

  void _drawBlossom(Canvas canvas, Offset center, double r) {
    final petalPaint = Paint()..color = const Color(0xFFE91E63).withValues(alpha: 0.42);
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
      r * 0.30,
      Paint()..color = const Color(0xFFFFC107).withValues(alpha: 0.85),
    );
  }

  void _paintStarryNight(Canvas canvas, Size size) {
    final moonPos = Offset(size.width * 0.18, size.height * 0.12);
    canvas.drawCircle(
      moonPos,
      62,
      Paint()..color = const Color(0xFF2979FF).withValues(alpha: 0.18),
    );
    canvas.drawCircle(
      moonPos,
      24,
      Paint()..color = const Color(0xFFFFEE58).withValues(alpha: 0.85),
    );
    canvas.drawCircle(
      Offset(moonPos.dx + 9, moonPos.dy - 5),
      22,
      Paint()..color = const Color(0xFF070E1F),
    );

    final starPaint = Paint()..color = Colors.white.withValues(alpha: 0.75);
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
      canvas.drawCircle(stars[i], i % 3 == 0 ? 2.6 : 1.5, starPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _SeasonalScenicPainter oldDelegate) {
    return oldDelegate.preset != preset;
  }
}
