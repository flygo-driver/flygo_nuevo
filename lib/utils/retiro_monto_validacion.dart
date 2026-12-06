import 'package:flygo_nuevo/config/retiro_billetera_constantes.dart';

/// Validación del monto en el diálogo de retiro (billetera v2 taxista).
class RetiroMontoValidacion {
  RetiroMontoValidacion._();

  static const double toleranciaSaldo = 0.004;

  /// Devuelve monto redondeado a 2 decimales si es válido; si no, `null` y [error].
  static ({double? monto, String? error}) evaluar({
    required String raw,
    required double saldoDisponible,
  }) {
    final t = raw.trim();
    if (t.isEmpty) {
      return (monto: null, error: 'Ingresá el monto a retirar.');
    }
    final parsed = double.tryParse(t.replaceAll(',', '.'));
    if (parsed == null || !parsed.isFinite) {
      return (monto: null, error: 'Monto no válido.');
    }
    if (parsed <= 0) {
      return (monto: null, error: 'Ingresá un monto mayor a cero.');
    }
    final monto = double.parse(parsed.toStringAsFixed(2));
    if (monto < RetiroBilleteraConstantes.kRetiroMinimo - toleranciaSaldo) {
      return (
        monto: null,
        error:
            'El retiro mínimo es ${RetiroBilleteraConstantes.kRetiroMinimo.toStringAsFixed(0)}.',
      );
    }
    if (monto <= RetiroBilleteraConstantes.kCostoRetiro + toleranciaSaldo) {
      return (
        monto: null,
        error:
            'El monto debe ser mayor a RD\$${RetiroBilleteraConstantes.kCostoRetiro.toStringAsFixed(0)} para cubrir el costo de transferencia.',
      );
    }
    if (monto > saldoDisponible + toleranciaSaldo) {
      return (
        monto: null,
        error: 'No podés retirar más de tu saldo disponible.',
      );
    }
    return (monto: monto, error: null);
  }

  static double? parseMontoSolo(String raw) {
    final t = raw.trim();
    if (t.isEmpty) return null;
    final parsed = double.tryParse(t.replaceAll(',', '.'));
    if (parsed == null || !parsed.isFinite || parsed <= 0) return null;
    return double.parse(parsed.toStringAsFixed(2));
  }
}
