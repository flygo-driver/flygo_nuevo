import 'package:cloud_functions/cloud_functions.dart';

/// Emisión e-CF solicitada por el pasajero desde la factura post-viaje.
class ClienteFiscalViajeService {
  ClienteFiscalViajeService._();

  static FirebaseFunctions get _fn =>
      FirebaseFunctions.instanceFor(region: 'us-central1');

  /// [tipo] = `consumo` (E32) o `credito` (E31, requiere [rnc]).
  static Future<Map<String, dynamic>> solicitarEmision({
    required String viajeId,
    required String tipo,
    String? rnc,
  }) async {
    final res = await _fn.httpsCallable('clienteSolicitarEmisionFiscalViaje').call(
      <String, dynamic>{
        'viajeId': viajeId.trim(),
        'tipo': tipo.trim().toLowerCase(),
        if (rnc != null && rnc.trim().isNotEmpty) 'rnc': rnc.trim(),
      },
    );
    final Object? raw = res.data;
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    return <String, dynamic>{'ok': false};
  }
}