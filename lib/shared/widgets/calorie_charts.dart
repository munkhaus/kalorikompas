import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/domain/analytics_engine.dart';
import '../../core/theme/app_theme.dart';
import 'nutrition_formatters.dart';

/// Calm radial Calorie Compass ring respecting reduced-motion settings.
class CalorieCompassRing extends StatelessWidget {
  const CalorieCompassRing({
    super.key,
    required this.consumedKcal,
    required this.targetKcal,
    required this.useKilojoules,
    required this.centerSubtitle,
  });

  final int consumedKcal;
  final int targetKcal;
  final bool useKilojoules;
  final String centerSubtitle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final remaining = targetKcal - consumedKcal;
    final isOver = remaining < 0;
    final progress =
        targetKcal <= 0 ? 0.0 : (consumedKcal / targetKcal).clamp(0.0, 1.0);
    final ringColor = isOver
        ? (isDark ? KaloriKompasTheme.warmAmberDark : KaloriKompasTheme.warmAmberLight)
        : scheme.primary;
    final trackColor = scheme.surfaceContainerHighest;
    final disableMotion = MediaQuery.disableAnimationsOf(context);
    final displayValue = NutritionFormatters.formatEnergyNumber(
      remaining.abs().toDouble(),
      useKilojoules: useKilojoules,
    );
    final unit = NutritionFormatters.energyUnitLabel(useKilojoules: useKilojoules);

    return SizedBox(
      width: 156,
      height: 156,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: progress),
        duration: disableMotion ? Duration.zero : const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
        builder: (context, animatedProgress, child) {
          return CustomPaint(
            painter: _CompassRingPainter(
              progress: animatedProgress,
              ringColor: ringColor,
              trackColor: trackColor,
            ),
            child: child,
          );
        },
        child: Center(
          child: Padding(
            padding: const EdgeInsetsDirectional.all(16),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    displayValue,
                    style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                          fontSize: 32,
                          fontWeight: FontWeight.w700,
                          fontFeatures: NutritionFormatters.tabular,
                        ),
                  ),
                  Text(
                    '$unit · $centerSubtitle',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CompassRingPainter extends CustomPainter {
  const _CompassRingPainter({
    required this.progress,
    required this.ringColor,
    required this.trackColor,
  });

  final double progress;
  final Color ringColor;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 12.0;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final progressPaint = Paint()
      ..color = ringColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);
    if (progress > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        progressPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CompassRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.ringColor != ringColor ||
        oldDelegate.trackColor != trackColor;
  }
}

/// Range-accurate daily calorie trend bar/line chart inheriting DefaultTextStyle.
class CalorieTrendChart extends StatelessWidget {
  const CalorieTrendChart({
    super.key,
    required this.points,
    required this.targetKcal,
    required this.useKilojoules,
  });

  final List<DailyTrendPoint> points;
  final int targetKcal;
  final bool useKilojoules;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseStyle = DefaultTextStyle.of(context).style.copyWith(
          fontSize: 12,
          color: scheme.onSurfaceVariant,
          fontFeatures: NutritionFormatters.tabular,
        );

    return SizedBox(
      height: 172,
      width: double.infinity,
      child: CustomPaint(
        painter: _CalorieTrendPainter(
          points: points,
          targetKcal: targetKcal,
          useKilojoules: useKilojoules,
          primaryColor: scheme.primary,
          overColor: isDark
              ? KaloriKompasTheme.warmAmberDark
              : KaloriKompasTheme.warmAmberLight,
          gridColor: scheme.outlineVariant,
          labelStyle: baseStyle,
          textDirection: Directionality.of(context),
        ),
      ),
    );
  }
}

class _CalorieTrendPainter extends CustomPainter {
  const _CalorieTrendPainter({
    required this.points,
    required this.targetKcal,
    required this.useKilojoules,
    required this.primaryColor,
    required this.overColor,
    required this.gridColor,
    required this.labelStyle,
    required this.textDirection,
  });

  final List<DailyTrendPoint> points;
  final int targetKcal;
  final bool useKilojoules;
  final Color primaryColor;
  final Color overColor;
  final Color gridColor;
  final TextStyle labelStyle;
  final TextDirection textDirection;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    const leftPad = 48.0;
    const rightPad = 8.0;
    const topPad = 12.0;
    const bottomPad = 24.0;
    final chartW = math.max(10.0, size.width - leftPad - rightPad);
    final chartH = math.max(10.0, size.height - topPad - bottomPad);

    var maxKcal = targetKcal * 1.25;
    for (final p in points) {
      if (p.kcal > maxKcal) maxKcal = p.kcal * 1.1;
    }
    maxKcal = math.max(maxKcal, 500.0);

    // Draw horizontal grid + Y labels (0, target, max).
    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.45)
      ..strokeWidth = 1.0;

    void drawYLabel(double valueKcal, double y) {
      final text = NutritionFormatters.formatEnergyNumber(
        valueKcal,
        useKilojoules: useKilojoules,
      );
      final tp = TextPainter(
        text: TextSpan(text: text, style: labelStyle),
        textDirection: textDirection,
      )..layout(maxWidth: leftPad - 6);
      tp.paint(canvas, Offset(0, y - tp.height / 2));
    }

    canvas.drawLine(
      Offset(leftPad, topPad + chartH),
      Offset(leftPad + chartW, topPad + chartH),
      gridPaint,
    );
    drawYLabel(0, topPad + chartH);
    drawYLabel(maxKcal, topPad);

    // Target reference dashed line.
    final targetY = topPad + chartH * (1.0 - (targetKcal / maxKcal).clamp(0.0, 1.0));
    final targetPaint = Paint()
      ..color = primaryColor.withValues(alpha: 0.75)
      ..strokeWidth = 1.5;
    const dash = 5.0;
    const gap = 4.0;
    var dx = leftPad;
    while (dx < leftPad + chartW) {
      canvas.drawLine(
        Offset(dx, targetY),
        Offset(math.min(dx + dash, leftPad + chartW), targetY),
        targetPaint,
      );
      dx += dash + gap;
    }
    drawYLabel(targetKcal.toDouble(), targetY);

    // Bars for <= 31 points, smooth line for 90d range so every range renders distinctly.
    if (points.length <= 31) {
      final slotW = chartW / points.length;
      final barW = math.max(3.0, math.min(20.0, slotW * 0.62));
      for (var i = 0; i < points.length; i++) {
        final p = points[i];
        if (!p.hasEntries) continue;
        final ratio = (p.kcal / maxKcal).clamp(0.0, 1.0);
        final h = chartH * ratio;
        final x = leftPad + (i * slotW) + (slotW - barW) / 2;
        final rect = RRect.fromRectAndCorners(
          Rect.fromLTWH(x, topPad + chartH - h, barW, h),
          topLeft: const Radius.circular(6),
          topRight: const Radius.circular(6),
        );
        final paint = Paint()
          ..color = p.kcal > (targetKcal * 1.10) ? overColor : primaryColor;
        canvas.drawRRect(rect, paint);
      }
    } else {
      final linePaint = Paint()
        ..color = primaryColor
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke;
      final path = Path();
      var started = false;
      for (var i = 0; i < points.length; i++) {
        final p = points[i];
        if (!p.hasEntries) continue;
        final x = leftPad + (i / math.max(1, points.length - 1)) * chartW;
        final y = topPad + chartH * (1.0 - (p.kcal / maxKcal).clamp(0.0, 1.0));
        if (!started) {
          path.moveTo(x, y);
          started = true;
        } else {
          path.lineTo(x, y);
        }
      }
      if (started) {
        canvas.drawPath(path, linePaint);
      }
    }

    // X-axis first, middle, and last CivilDate labels.
    final labelIndices = <int>{0, points.length ~/ 2, points.length - 1}.toList()..sort();
    for (final i in labelIndices) {
      final d = points[i].date;
      final lbl = '${d.day}/${d.month}';
      final tp = TextPainter(
        text: TextSpan(text: lbl, style: labelStyle),
        textDirection: textDirection,
      )..layout();
      final frac = points.length <= 1 ? 0.0 : i / (points.length - 1);
      final x = (leftPad + frac * chartW - tp.width / 2)
          .clamp(leftPad, leftPad + chartW - tp.width);
      tp.paint(canvas, Offset(x, topPad + chartH + 6));
    }
  }

  @override
  bool shouldRepaint(covariant _CalorieTrendPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.targetKcal != targetKcal ||
        oldDelegate.useKilojoules != useKilojoules;
  }
}
