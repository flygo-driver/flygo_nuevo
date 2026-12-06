import 'package:cloud_functions/cloud_functions.dart';

import 'package:flygo_nuevo/servicios/pagos/azul_payment_service.dart';
import 'package:flygo_nuevo/servicios/viajes_repo.dart';

/// Regulariza un viaje cerrado con tarjeta sin cobrar → efectivo (libera pedir otro).
abstract final class ClienteDeudaTarjetaRegularizar {
  ClienteDeudaTarjetaRegularizar._();

  static Future<void> cambiarPendienteAEfectivo({
    required String viajeId,
  }) async {
    final String id = viajeId.trim();
    if (id.isEmpty) {
      throw StateError('Viaje inválido.');
    }
    try {
      await ViajesRepo.actualizarMetodoPagoViaje(
        viajeId: id,
        metodoPago: 'efectivo',
      );
    } on FirebaseFunctionsException catch (e) {
      final String code = e.code.trim().toLowerCase();
      if (code == 'internal' || code == 'unavailable') {
        await AzulPaymentService.cambiarTarjetaAEfectivo(viajeId: id);
        return;
      }
      rethrow;
    }
  }
}