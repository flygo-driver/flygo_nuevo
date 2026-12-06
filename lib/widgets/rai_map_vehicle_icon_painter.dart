import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Vehículo estilo Uber: cuerpo claro, cristales oscuros, sombra suave.
/// El morro apunta hacia **arriba** (norte cuando rotation = 0 en Google Maps).
class RaiMapVehicleIconPainter extends CustomPainter {
  RaiMapVehicleIconPainter({
    this.accentColor,
    this.assigned = false,
    this.highlightRing = false,
  });

  final Color? accentColor;
  final bool assigned;
  final bool highlightRing;

  @override
  void paint(Canvas canvas, Size size) {
    final double s = size.width / 128;
    canvas.scale(s);

    const Offset c = Offset(64, 62);

    canvas.save();
    canvas.translate(c.dx, c.dy);

    final Paint shadow = Paint()
      ..color = const Color(0x45000000)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, 26), width: 52, height: 18),
      shadow,
    );

    final Path body = _sedanBodyPath();
    final Rect bodyBounds = body.getBounds();

    final Paint bodyFill = Paint()
      ..shader = ui.Gradient.linear(
        const Offset(-22, -38),
        const Offset(28, 32),
        const <Color>[
          Color(0xFFFFFFFF),
          Color(0xFFF3F5F7),
          Color(0xFFE1E6EA),
        ],
        <double>[0.0, 0.55, 1.0],
      );
    canvas.drawPath(body, bodyFill);

    final Paint bodyStroke = Paint()
      ..color = const Color(0xFF8E959D)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.35
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(body, bodyStroke);

    final Path hood = Path()
      ..moveTo(-10, -32)
      ..lineTo(10, -32)
      ..lineTo(8, -22)
      ..lineTo(-8, -22)
      ..close();
    canvas.drawPath(
      hood,
      Paint()..color = const Color(0xFFDDE2E6),
    );

    final RRect glass = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-11, -28, 11, -10),
      const Radius.circular(5),
    );
    canvas.drawRRect(
      glass,
      Paint()..color = const Color(0xFF1F2A33),
    );
    canvas.drawRRect(
      glass,
      Paint()
        ..color = const Color(0x66FFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8,
    );

    final RRect rearGlass = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-9, 6, 9, 16),
      const Radius.circular(4),
    );
    canvas.drawRRect(
      rearGlass,
      Paint()..color = const Color(0xFF2C3842),
    );

    _wheel(canvas, const Offset(-16, 8));
    _wheel(canvas, const Offset(16, 8));
    _wheel(canvas, const Offset(-16, -6));
    _wheel(canvas, const Offset(16, -6));

    canvas.drawCircle(
      const Offset(-18, -14),
      2.2,
      Paint()..color = const Color(0xFF2A2F35),
    );
    canvas.drawCircle(
      const Offset(18, -14),
      2.2,
      Paint()..color = const Color(0xFF2A2F35),
    );

    final Color ring =
        accentColor ?? const Color(0xFF00C853);
    if (highlightRing || assigned || accentColor != null) {
      final double w = assigned ? 3.6 : 2.6;
      canvas.drawPath(
        body,
        Paint()
          ..color = ring.withValues(alpha: assigned ? 0.95 : 0.82)
          ..style = PaintingStyle.stroke
          ..strokeWidth = w,
      );
    }

    if (assigned) {
      canvas.drawCircle(
        Offset(bodyBounds.center.dx, bodyBounds.top - 4),
        4.5,
        Paint()..color = ring,
      );
    }

    canvas.restore();
  }

  static Path _sedanBodyPath() {
    return Path()
      ..moveTo(0, -40)
      ..cubicTo(-18, -36, -22, -18, -20, -2)
      ..cubicTo(-22, 12, -18, 26, 0, 30)
      ..cubicTo(18, 26, 22, 12, 20, -2)
      ..cubicTo(22, -18, 18, -36, 0, -40)
      ..close();
  }

  static void _wheel(Canvas canvas, Offset center) {
    canvas.drawOval(
      Rect.fromCenter(center: center, width: 9, height: 13),
      Paint()..color = const Color(0xFF1A1D21),
    );
    canvas.drawOval(
      Rect.fromCenter(center: center, width: 4, height: 5),
      Paint()..color = const Color(0xFFD0D4D8),
    );
  }

  @override
  bool shouldRepaint(covariant RaiMapVehicleIconPainter oldDelegate) {
    return oldDelegate.accentColor != accentColor ||
        oldDelegate.assigned != assigned ||
        oldDelegate.highlightRing != highlightRing;
  }
}