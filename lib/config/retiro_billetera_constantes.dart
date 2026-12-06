/// Constantes del retiro billetera v2 (tarjetas). Deben coincidir con Cloud Functions.
abstract final class RetiroBilleteraConstantes {
  static const double kCostoRetiro = 25.0;
  static const double kRetiroMinimo = 500.0;

  /// Neto que recibe el taxista en el banco (costo descontado del monto solicitado).
  static double montoNetoBanco(double montoSolicitado) {
    final neto = montoSolicitado - kCostoRetiro;
    if (neto <= 0) return 0;
    return double.parse(neto.toStringAsFixed(2));
  }
}
