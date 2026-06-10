import 'package:flutter/material.dart';

/// Sparkline chart with filled area, grid lines and axis labels.
/// Renders the last [data] points scaled to [maxValue] on the Y axis.
class SparkLine extends StatelessWidget {
  const SparkLine({
    super.key,
    required this.data,
    required this.color,
    this.maxValue = 100,
    this.strokeWidth = 1.5,
  });

  final List<double> data;
  final Color color;
  final double maxValue;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(double.infinity, 80),
      painter: _SparkLinePainter(
        data: data,
        color: color,
        maxValue: maxValue,
        strokeWidth: strokeWidth,
      ),
    );
  }
}

class _SparkLinePainter extends CustomPainter {
  _SparkLinePainter({
    required this.data,
    required this.color,
    required this.maxValue,
    required this.strokeWidth,
  });

  final List<double> data;
  final Color color;
  final double maxValue;
  final double strokeWidth;

  static const _labelFontSize = 9.0;
  static const _labelPadding = 14.0; // reserva espaço para labels no eixo Y

  @override
  void paint(Canvas canvas, Size size) {
    final chartH = size.height - _labelPadding;
    final chartW = size.width;
    final effective = maxValue <= 0 ? 1.0 : maxValue;

    // ── Grid lines (25%, 50%, 75%, 100%) ──────────────────────────────────
    final gridPaint = Paint()
      ..color = const Color(0xFF2A2A45)
      ..strokeWidth = 0.5;

    for (final pct in [0.25, 0.5, 0.75, 1.0]) {
      final y = chartH - chartH * pct;
      canvas.drawLine(Offset(0, y), Offset(chartW, y), gridPaint);
    }

    // ── Y-axis labels ─────────────────────────────────────────────────────
    final labelColor = color.withOpacity(0.5);
    _paintText(canvas, '0',   Offset(2, chartH - _labelFontSize - 1), labelColor);
    _paintText(canvas, '50',  Offset(2, chartH * 0.5 - _labelFontSize / 2), labelColor);
    _paintText(canvas, '100', Offset(2, 0), labelColor);

    // ── Sparkline ─────────────────────────────────────────────────────────
    if (data.length < 2) return;

    // Preenche com zeros à esquerda para ocupar sempre a largura total
    const totalPoints = 60;
    final padded = List<double>.filled(totalPoints, 0)
      ..setRange(totalPoints - data.length, totalPoints, data);

    Offset toOffset(int i) {
      final x = i / (totalPoints - 1) * chartW;
      final y = chartH - (padded[i] / effective * chartH).clamp(0.0, chartH);
      return Offset(x, y);
    }

    final linePath  = Path();
    final fillPath  = Path();

    linePath.moveTo(toOffset(0).dx, toOffset(0).dy);
    fillPath
      ..moveTo(0, chartH)
      ..lineTo(toOffset(0).dx, toOffset(0).dy);

    for (var i = 1; i < totalPoints; i++) {
      final prev = toOffset(i - 1);
      final curr = toOffset(i);
      final cp1  = Offset((prev.dx + curr.dx) / 2, prev.dy);
      final cp2  = Offset((prev.dx + curr.dx) / 2, curr.dy);
      linePath.cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, curr.dx, curr.dy);
      fillPath.cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, curr.dx, curr.dy);
    }

    fillPath
      ..lineTo(chartW, chartH)
      ..close();

    // Fill
    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withOpacity(0.35), color.withOpacity(0.0)],
        ).createShader(Rect.fromLTWH(0, 0, chartW, chartH))
        ..style = PaintingStyle.fill,
    );

    // Line
    canvas.drawPath(
      linePath,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // Current value dot
    final last = toOffset(totalPoints - 1);
    canvas.drawCircle(
      last,
      3,
      Paint()..color = color,
    );
  }

  void _paintText(Canvas canvas, String text, Offset offset, Color color) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: _labelFontSize,
          fontWeight: FontWeight.w500,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(_SparkLinePainter old) =>
      old.data != data || old.maxValue != maxValue || old.color != color;
}