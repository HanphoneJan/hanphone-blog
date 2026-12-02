import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';
import '../../data/model/admin_stats.dart';

/// 月度趋势折线图（不引入图表依赖）。
class AdminTrendChart extends StatelessWidget {
  const AdminTrendChart({super.key, required this.points, this.height = 190});

  final List<AdminMonthly> points;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.fromLTRB(10, 12, 12, 8),
      child: CustomPaint(
        painter: _TrendPainter(
          points: points,
          line: scheme.primary,
          grid: scheme.outline.withValues(alpha: 0.18),
          label: scheme.onSurfaceVariant,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter({
    required this.points,
    required this.line,
    required this.grid,
    required this.label,
  });

  final List<AdminMonthly> points;
  final Color line;
  final Color grid;
  final Color label;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    const left = 38.0;
    const bottom = 22.0;
    const top = 8.0;
    final chartWidth = math.max(1.0, size.width - left - 4);
    final chartHeight = math.max(1.0, size.height - bottom - top);
    final maxValue = points.map((point) => point.value).fold<int>(0, math.max);
    final yMax = maxValue <= 0 ? 1 : maxValue;
    final step = _niceStep(yMax);
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    final textPainter = TextPainter(textDirection: TextDirection.ltr);

    // 横向网格 + 纵轴刻度
    var tick = 0.0;
    while (tick <= yMax + step) {
      final y = top + chartHeight * (1 - tick / (step * 4));
      if (y < top - 0.5 || y > top + chartHeight + 0.5) {
        tick += step;
        continue;
      }
      canvas.drawLine(Offset(left, y), Offset(left + chartWidth, y), gridPaint);
      textPainter
        ..text = TextSpan(
          text: tick >= 10000
              ? '${(tick / 10000).toStringAsFixed(1)}w'
              : tick == tick.roundToDouble()
              ? '${tick.toInt()}'
              : tick.toStringAsFixed(1),
          style: TextStyle(color: label, fontSize: 9),
        )
        ..layout();
      textPainter.paint(
        canvas,
        Offset(left - textPainter.width - 5, y - textPainter.height / 2),
      );
      tick += step;
    }

    final dx = points.length == 1 ? 0.0 : chartWidth / (points.length - 1);
    final offsets = <Offset>[
      for (var index = 0; index < points.length; index++)
        Offset(
          left + dx * index,
          top + chartHeight * (1 - points[index].value / (step * 4)),
        ),
    ];

    final fillPath = Path()..moveTo(left, top + chartHeight);
    for (final offset in offsets) {
      fillPath.lineTo(offset.dx, offset.dy);
    }
    fillPath
      ..lineTo(left + chartWidth, top + chartHeight)
      ..close();
    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            line.withValues(alpha: 0.22),
            line.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromLTWH(left, top, chartWidth, chartHeight)),
    );

    final path = Path()..moveTo(offsets.first.dx, offsets.first.dy);
    for (var index = 1; index < offsets.length; index++) {
      path.lineTo(offsets[index].dx, offsets[index].dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    for (final offset in offsets) {
      canvas.drawCircle(offset, 2.6, Paint()..color = line);
      canvas.drawCircle(offset, 1.2, Paint()..color = Colors.white);
    }

    // 横轴月份：最多显示 7 个，避免拥挤
    final labelEvery = math.max(1, (points.length / 7).ceil());
    for (var index = 0; index < points.length; index++) {
      if (index % labelEvery != 0 && index != points.length - 1) continue;
      final text = points[index].label;
      final month = text.length >= 7 ? text.substring(5) : text;
      textPainter
        ..text = TextSpan(
          text: L10n.tr('{month}月', {'month': int.tryParse(month) ?? month}),
          style: TextStyle(color: label, fontSize: 9),
        )
        ..layout();
      final x = (offsets[index].dx - textPainter.width / 2).clamp(
        left - 4,
        size.width - textPainter.width,
      );
      textPainter.paint(canvas, Offset(x, top + chartHeight + 5));
    }
  }

  double _niceStep(int maxValue) {
    final rough = maxValue / 4;
    final power = math
        .pow(10, (math.log(rough) / math.ln10).floor())
        .toDouble();
    final normalized = rough / power;
    final nice = normalized <= 1
        ? 1.0
        : normalized <= 2
        ? 2.0
        : normalized <= 5
        ? 5.0
        : 10.0;
    return math.max(1, nice * power);
  }

  @override
  bool shouldRepaint(covariant _TrendPainter oldDelegate) {
    return oldDelegate.points != points || oldDelegate.line != line;
  }
}
