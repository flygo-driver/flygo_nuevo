import 'package:flygo_nuevo/navegacion/post_viaje_cliente_nav.dart';

/// Orden empresarial: primero [FacturaViaje] del espejo, después comprobante Bola.
abstract final class BolaPostFacturaCierreSync {
  BolaPostFacturaCierreSync._();

  static String viajeEspejoDesdeBola(Map<String, dynamic> bolaData) {
    return (bolaData['viajeEspejoId'] ?? bolaData['viajeCompletadoId'] ?? '')
        .toString()
        .trim();
  }

  /// Espera a que el cliente termine factura/recibo del viaje RAI enlazado.
  static Future<bool> esperarCierreViajeEspejo({
    required Map<String, dynamic> bolaData,
    Duration maxEspera = const Duration(seconds: 50),
    Duration intervalo = const Duration(milliseconds: 400),
  }) async {
    final String viajeId = viajeEspejoDesdeBola(bolaData);
    if (viajeId.isEmpty) return true;

    final DateTime limite = DateTime.now().add(maxEspera);
    while (DateTime.now().isBefore(limite)) {
      if (!PostViajeClienteNav.cierreEnCursoParaViaje(viajeId)) {
        return true;
      }
      await Future<void>.delayed(intervalo);
    }
    return !PostViajeClienteNav.cierreEnCursoParaViaje(viajeId);
  }
}