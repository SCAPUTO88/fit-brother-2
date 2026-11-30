import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

class ChartPoint {
  final String label;
  final double value;

  const ChartPoint({required this.label, required this.value});
}

class MetricLineChartCard extends StatelessWidget {
  final String title;
  final String unit;
  final List<ChartPoint> points;
  final Color? accentColor;
  final String emptyMessage;

  const MetricLineChartCard({
    super.key,
    required this.title,
    required this.unit,
    required this.points,
    this.accentColor,
    this.emptyMessage = 'Sem registros suficientes para exibir o gráfico.',
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.fitColors;
    final lineColor = accentColor ?? colors.accentText;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                if (points.isNotEmpty)
                  Text(
                    '${points.last.value.toStringAsFixed(1)} $unit',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: lineColor,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (points.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Text(
                  emptyMessage,
                  style: TextStyle(color: colors.textSecondary),
                ),
              )
            else ...[
              SizedBox(
                height: 160,
                width: double.infinity,
                child: CustomPaint(
                  painter: _LineChartPainter(
                    points: points,
                    color: lineColor,
                    gridColor: colors.border,
                    dotInnerColor: colors.surface,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _shortDate(points.first.label),
                    style: TextStyle(fontSize: 11, color: colors.textSecondary),
                  ),
                  if (points.length > 1)
                    Text(
                      _shortDate(points.last.label),
                      style: TextStyle(fontSize: 11, color: colors.textSecondary),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class WeeklyBarChartCard extends StatelessWidget {
  final String title;
  final String unit;
  final List<ChartPoint> bars;
  final Color? barColor;
  final String emptyMessage;

  const WeeklyBarChartCard({
    super.key,
    required this.title,
    required this.unit,
    required this.bars,
    this.barColor,
    this.emptyMessage = 'Nenhuma sessão registrada nas últimas semanas.',
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.fitColors;
    final activeBarColor = barColor ?? colors.accent;
    final maxVal = bars.isEmpty
        ? 1.0
        : math.max(1.0, bars.map((b) => b.value).reduce(math.max));

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            if (bars.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Text(
                  emptyMessage,
                  style: TextStyle(color: colors.textSecondary),
                ),
              )
            else
              SizedBox(
                height: 150,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: bars.map((bar) {
                    final ratio = (bar.value / maxVal).clamp(0.08, 1.0);
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              bar.value == bar.value.roundToDouble()
                                  ? '${bar.value.toInt()}$unit'
                                  : '${bar.value.toStringAsFixed(0)}$unit',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: colors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Expanded(
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: FractionallySizedBox(
                                  heightFactor: ratio,
                                  widthFactor: 0.72,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: activeBarColor,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _shortDate(bar.label),
                              style: TextStyle(
                                fontSize: 10,
                                color: colors.textSecondary,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _LineChartPainter extends CustomPainter {
  final List<ChartPoint> points;
  final Color color;
  final Color gridColor;
  final Color dotInnerColor;

  _LineChartPainter({
    required this.points,
    required this.color,
    required this.gridColor,
    required this.dotInnerColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    const topPad = 14.0;
    const bottomPad = 14.0;
    const leftPad = 10.0;
    const rightPad = 10.0;
    final usableW = math.max(1.0, size.width - leftPad - rightPad);
    final usableH = math.max(1.0, size.height - topPad - bottomPad);

    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.6)
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = topPad + (usableH * i / 3);
      canvas.drawLine(
        Offset(leftPad, y),
        Offset(size.width - rightPad, y),
        gridPaint,
      );
    }

    var minVal = points.map((p) => p.value).reduce(math.min);
    var maxVal = points.map((p) => p.value).reduce(math.max);
    if ((maxVal - minVal).abs() < 0.01) {
      minVal -= 1;
      maxVal += 1;
    }

    final offsets = <Offset>[];
    for (var i = 0; i < points.length; i++) {
      final dx = points.length == 1
          ? leftPad + usableW / 2
          : leftPad + usableW * (i / (points.length - 1));
      final norm = (points[i].value - minVal) / (maxVal - minVal);
      final dy = topPad + usableH * (1 - norm);
      offsets.add(Offset(dx, dy));
    }

    if (offsets.length > 1) {
      final path = Path()..moveTo(offsets.first.dx, offsets.first.dy);
      for (var i = 1; i < offsets.length; i++) {
        path.lineTo(offsets[i].dx, offsets[i].dy);
      }

      final fillPath = Path.from(path)
        ..lineTo(offsets.last.dx, topPad + usableH)
        ..lineTo(offsets.first.dx, topPad + usableH)
        ..close();

      final fillPaint = Paint()
        ..color = color.withValues(alpha: 0.14)
        ..style = PaintingStyle.fill;
      canvas.drawPath(fillPath, fillPaint);

      final linePaint = Paint()
        ..color = color
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(path, linePaint);
    }

    final dotPaint = Paint()..color = color;
    final innerPaint = Paint()..color = dotInnerColor;
    for (final pt in offsets) {
      canvas.drawCircle(pt, 5, dotPaint);
      canvas.drawCircle(pt, 2.2, innerPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _LineChartPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.color != color ||
        oldDelegate.gridColor != gridColor ||
        oldDelegate.dotInnerColor != dotInnerColor;
  }
}

String _shortDate(String isoDate) {
  final parts = isoDate.split('-');
  if (parts.length == 3) {
    return '${parts[2]}/${parts[1]}';
  }
  return isoDate;
}
