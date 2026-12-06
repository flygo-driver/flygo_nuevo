/// Evita timbre al reentrar al pool tras finalizar un viaje (ofertas que ya estaban
/// en pantalla no deben sonar como "nuevas").
abstract final class PoolTimbreReentradaGuard {
  PoolTimbreReentradaGuard._();

  /// Cubre factura/post-viaje y vuelta al pool sin timbrar ofertas viejas.
  static const Duration _ventanaSilencioTrasFinalizar = Duration(seconds: 60);

  static int? _silenciarHastaMs;

  /// Activa silencio inteligente tras cerrar un viaje (no es una oferta nueva).
  static void marcarTrasFinalizarViaje({
    Duration? duracion,
  }) {
    final Duration ventana = duracion ?? _ventanaSilencioTrasFinalizar;
    final int hasta =
        DateTime.now().millisecondsSinceEpoch + ventana.inMilliseconds;
    final int? prev = _silenciarHastaMs;
    if (prev == null || hasta > prev) {
      _silenciarHastaMs = hasta;
    }
  }

  static bool get activo {
    final int? hasta = _silenciarHastaMs;
    if (hasta == null) return false;
    if (DateTime.now().millisecondsSinceEpoch > hasta) {
      _silenciarHastaMs = null;
      return false;
    }
    return true;
  }

}
