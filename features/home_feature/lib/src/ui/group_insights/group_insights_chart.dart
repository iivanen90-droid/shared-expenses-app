import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:home_feature/src/domain/entity/group_insights.dart';

class GroupInsightsChart extends StatelessWidget {
  const GroupInsightsChart({required this.summary, required this.colors, super.key});

  final GroupInsights summary;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) => Semantics(
    identifier: 'insights_chart',
    child: ExcludeSemantics(
      child: CustomPaint(
        size: const Size.square(176),
        painter: _InsightsRingPainter(summary: summary, colors: colors),
      ),
    ),
  );
}

class _InsightsRingPainter extends CustomPainter {
  const _InsightsRingPainter({required this.summary, required this.colors});

  final GroupInsights summary;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final shortestSide = size.shortestSide;
    final stroke = shortestSide * 0.24;
    final center = size.center(Offset.zero);
    final radius = (shortestSide - stroke) / 2;
    final bounds = Rect.fromCircle(center: center, radius: radius);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;

    var startAngle = -math.pi / 2;
    for (final (index, category) in summary.categories.indexed) {
      final share = category.amount / summary.total;
      final sweepAngle = share * 2 * math.pi;
      paint.color = colors[index];
      canvas.drawArc(bounds, startAngle, sweepAngle, false, paint);
      startAngle += sweepAngle;
    }
  }

  @override
  bool shouldRepaint(_InsightsRingPainter oldDelegate) {
    return summary != oldDelegate.summary || colors != oldDelegate.colors;
  }
}
