import 'package:cloud_functions/cloud_functions.dart';

enum RetiroBilleteraErrorKind {
  datosBancarios,
  saldoInsuficiente,
  retiroMinimo,
  montoInvalido,
  otro,
}

class RetiroBilleteraException implements Exception {
  RetiroBilleteraException(this.message, {this.kind = RetiroBilleteraErrorKind.otro});

  final String message;
  final RetiroBilleteraErrorKind kind;

  @override
  String toString() => message;
}

class BilleteraV2Repo {
  BilleteraV2Repo._();

  static FirebaseFunctions get _fn =>
      FirebaseFunctions.instanceFor(region: 'us-central1');

  static RetiroBilleteraErrorKind _kindDesdeMensaje(String? raw) {
    final msg = (raw ?? '').toLowerCase();
    if (msg.contains('datos bancarios')) {
      return RetiroBilleteraErrorKind.datosBancarios;
    }
    if (msg.contains('saldo disponible') ||
        msg.contains('supera tu saldo') ||
        msg.contains('saldo_insuficiente')) {
      return RetiroBilleteraErrorKind.saldoInsuficiente;
    }
    if (msg.contains('monto inválido') || msg.contains('monto invalido')) {
      return RetiroBilleteraErrorKind.montoInvalido;
    }
    if (msg.contains('retiro mínimo') || msg.contains('retiro minimo')) {
      return RetiroBilleteraErrorKind.retiroMinimo;
    }
    return RetiroBilleteraErrorKind.otro;
  }

  static double _leerSaldoFavorRespuesta(Map<String, dynamic>? data) {
    final raw = data?['saldoAFavor'];
    if (raw is num && raw.isFinite) {
      return raw.toDouble().clamp(0, double.infinity);
    }
    throw RetiroBilleteraException(
      'Retiro registrado, pero no pudimos leer el saldo actualizado.',
    );
  }

  /// [montoSolicitado] = total a debitar de la billetera (el neto al banco es −RD$25 en el servidor).
  static Future<double> solicitarRetiro({required double montoSolicitado}) async {
    if (!montoSolicitado.isFinite || montoSolicitado <= 0) {
      throw RetiroBilleteraException(
        'Monto inválido',
        kind: RetiroBilleteraErrorKind.montoInvalido,
      );
    }
    try {
      final result = await _fn
          .httpsCallable('solicitarRetiroBilleteraV2')
          .call<Map<String, dynamic>>(
        {
          'montoSolicitado':
              double.parse(montoSolicitado.toStringAsFixed(2)),
        },
      );
      return _leerSaldoFavorRespuesta(result.data);
    } on FirebaseFunctionsException catch (e) {
      final msg = e.message?.trim();
      final kind = _kindDesdeMensaje(msg);
      if (msg != null && msg.isNotEmpty) {
        throw RetiroBilleteraException(msg, kind: kind);
      }
      throw RetiroBilleteraException(
        'No se pudo solicitar el retiro (${e.code}).',
        kind: kind,
      );
    }
  }
}
