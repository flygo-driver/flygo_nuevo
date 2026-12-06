import 'package:cloud_functions/cloud_functions.dart';

/// Callables admin — e-CF Pronesoft / DGII.
class AdminFiscalDgiiService {
  AdminFiscalDgiiService._();

  static FirebaseFunctions get _fn =>
      FirebaseFunctions.instanceFor(region: 'us-central1');

  static Future<Map<String, dynamic>> reemitirFiscalViaje({
    required String viajeId,
  }) async {
    final res = await _fn.httpsCallable('adminReemitirFiscalViaje').call(
      <String, dynamic>{'viajeId': viajeId.trim()},
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  static Future<Map<String, dynamic>> emitirNotaCreditoViaje({
    required String viajeId,
    String motivo = '',
    double? montoReembolso,
  }) async {
    final Map<String, dynamic> body = <String, dynamic>{
      'viajeId': viajeId.trim(),
      if (motivo.trim().isNotEmpty) 'motivo': motivo.trim(),
      if (montoReembolso != null) 'montoReembolso': montoReembolso,
    };
    final res =
        await _fn.httpsCallable('adminEmitirNotaCreditoViaje').call(body);
    return Map<String, dynamic>.from(res.data as Map);
  }
}