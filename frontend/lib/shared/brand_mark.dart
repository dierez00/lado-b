import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/theme/lado_b_theme.dart';

/// The record groove opens at the point where the tonearm meets it.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key});

  @override
  Widget build(BuildContext context) {
    return const ExcludeSemantics(
      child: SizedBox.square(
        dimension: 28,
        child: CustomPaint(painter: _BrandPainter()),
      ),
    );
  }
}

class _BrandPainter extends CustomPainter {
  const _BrandPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..color = LadoBColors.accent;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: size.width * 0.39),
      -math.pi / 6,
      math.pi * 1.73,
      false,
      paint,
    );
    canvas.drawCircle(center, size.width * 0.21, paint);
    canvas.drawLine(
      center.translate(size.width * 0.12, -size.width * 0.07),
      center.translate(size.width * 0.38, -size.width * 0.36),
      paint,
    );
  }

  @override
  bool shouldRepaint(_BrandPainter oldDelegate) => false;
}
