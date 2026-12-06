/// Paridad con `functions/src/facturacion/calculadora_costos.ts` (fee al pasajero tarjeta).
abstract final class CalculadoraCostosService {
  CalculadoraCostosService._();

  static const double pctFeeTarjeta = 0.045;
  static const double feeMinimoTarjetaRd = 15;

  /// Mismo redondeo que el backend: 2 decimales RD$.
  static double redondearRd(double valor) {
    if (!valor.isFinite) return 0;
    return (valor * 100).roundToDouble() / 100;
  }

  static double serviceFeeTarjeta(double tarifaBase) {
    final base = redondearRd(tarifaBase);
    if (base < 0) return 0;
    return redondearRd(
      base * pctFeeTarjeta > feeMinimoTarjetaRd
          ? base * pctFeeTarjeta
          : feeMinimoTarjetaRd,
    );
  }

  /// `categoria`: efectivo | transferencia | tarjeta
  static bool aplicaFeeTarjeta(String categoria) {
    final c = categoria.trim().toLowerCase();
    return c == 'tarjeta';
  }

  static double totalPasajero(double tarifaBase, String categoriaMetodo) {
    final base = redondearRd(tarifaBase);
    if (!aplicaFeeTarjeta(categoriaMetodo)) return base;
    return redondearRd(base + serviceFeeTarjeta(base));
  }
}
