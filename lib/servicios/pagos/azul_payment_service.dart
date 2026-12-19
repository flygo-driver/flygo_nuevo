import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';

import 'package:flygo_nuevo/utils/pago_tarjeta_cliente_gate.dart';

/// Cliente → Cloud Functions AZUL (Fase 6 cableado).
class AzulPaymentService {
  AzulPaymentService._();

  static FirebaseFunctions get _fn =>
      FirebaseFunctions.instanceFor(region: 'us-central1');

  static void _logDebug(String msg) {
    if (kDebugMode) debugPrint('[AZUL] $msg');
  }

  static void logSessionResult(String etapa, AzulPaymentSessionResult res) {
    if (!kDebugMode) return;
    final String url = res.launchUrl ?? '';
    final Uri? uri = url.isNotEmpty ? Uri.tryParse(url) : null;
    _logDebug(
      '$etapa ok=${res.ok} alreadyPaid=${res.alreadyPaid} omitido=${res.omitido} '
      'notConfigured=${res.notConfigured} '
      'useStub=${res.useStub} viajeId=${res.viajeId ?? '-'} '
      'launchUrlLen=${url.length} launchHost=${uri?.host ?? '-'} '
      'orderQuery=${uri?.queryParameters['order'] ?? uri?.queryParameters['viajeId'] ?? '-'} '
      'msg=${res.message ?? '-'}',
    );
  }

  static Future<AzulPaymentSessionResult> createSession({
    required String viajeId,
  }) async {
    if (!PagoTarjetaClienteGate.cobroHabilitado) {
      _logDebug(
        'createSession bloqueado gate cobroHabilitado=false viajeId=$viajeId',
      );
      return AzulPaymentSessionResult.notConfigured(
        message: PagoTarjetaClienteGate.mensaje,
      );
    }
    _logDebug('createSession inicio viajeId=$viajeId');
    try {
      final res = await _fn.httpsCallable('azulCreatePaymentSession').call(
        <String, dynamic>{'viajeId': viajeId},
      );
      final AzulPaymentSessionResult parsed = AzulPaymentSessionResult.fromMap(
        Map<String, dynamic>.from(res.data as Map),
      );
      logSessionResult('createSession', parsed);
      return parsed;
    } on FirebaseFunctionsException catch (e) {
      _logDebug(
        'createSession FirebaseFunctionsException code=${e.code} '
        'message=${e.message} details=${e.details}',
      );
      if (e.code == 'failed-precondition' &&
          (e.message ?? '').contains('AZUL_NOT_CONFIGURED')) {
        return AzulPaymentSessionResult.notConfigured(
          message: e.message ?? 'AZUL no configurado',
        );
      }
      rethrow;
    }
  }

  static Future<AzulPaymentSessionResult> createRecargaTaxistaSession({
    required double montoRd,
  }) async {
    try {
      final res = await _fn.httpsCallable('azulCreateRecargaTaxistaSession').call(
        <String, dynamic>{'montoRd': montoRd},
      );
      return AzulPaymentSessionResult.fromMap(
        Map<String, dynamic>.from(res.data as Map),
      );
    } on FirebaseFunctionsException catch (e) {
      if (e.code == 'failed-precondition' &&
          (e.message ?? '').contains('AZUL_NOT_CONFIGURED')) {
        return AzulPaymentSessionResult.notConfigured(
          message: e.message ?? 'AZUL no configurado',
        );
      }
      return AzulPaymentSessionResult.failedPrecondition(
        message: mensajeRecargaAzulLegible(e.message),
        codigo: e.code,
      );
    }
  }

  static Future<bool> cancelarRecargaTaxistaPendiente({
    required String recargaId,
  }) async {
    try {
      await _fn.httpsCallable('azulCancelarRecargaTaxistaPendiente').call(
        <String, dynamic>{'recargaId': recargaId.trim()},
      );
      limpiarRecargaPagoEnCurso(recargaId);
      return true;
    } on FirebaseFunctionsException catch (e) {
      _logDebug(
        'cancelarRecargaTaxistaPendiente code=${e.code} message=${e.message}',
      );
      return false;
    }
  }

  /// Mensaje corto para UI (sin stack trace del plugin).
  static const String paymentLaunchBaseUrl =
      'https://us-central1-flygo-rd.cloudfunctions.net/azulPaymentLaunch';

  static String launchUrlDesdeOrderId(String azulOrderId) {
    final order = azulOrderId.trim();
    if (order.isEmpty) return '';
    return '$paymentLaunchBaseUrl?order=${Uri.encodeComponent(order)}';
  }

  static String mensajeRecargaAzulLegible(String? raw) {
    final msg = (raw ?? '').trim();
    if (msg.isEmpty) return 'No se pudo iniciar la recarga con tarjeta.';
    if (msg.contains('RECARGA_AZUL_MONTO_DISTINTO:')) {
      final parte = msg.split(':').last.trim();
      return 'Ya tenés una recarga de RD\$$parte en AZUL. '
          'Continuá ese pago o cancelala para elegir otro monto.';
    }
    if (msg.contains('Ya tienes una recarga en curso')) {
      return 'Tenés una recarga con tarjeta en curso. '
          'Completala en AZUL o cancelala para intentar de nuevo.';
    }
    const int maxLen = 220;
    if (msg.length <= maxLen) return msg;
    return '${msg.substring(0, maxLen)}…';
  }

  static Future<Map<String, dynamic>> verifyPayment({
    required String viajeId,
  }) async {
    _logDebug('verifyPayment inicio viajeId=$viajeId');
    try {
      final res = await _fn.httpsCallable('azulVerifyPayment').call(
        <String, dynamic>{'viajeId': viajeId},
      );
      final Map<String, dynamic> data =
          Map<String, dynamic>.from(res.data as Map);
      _logDebug(
        'verifyPayment ok data=$data',
      );
      return data;
    } on FirebaseFunctionsException catch (e) {
      _logDebug(
        'verifyPayment FirebaseFunctionsException code=${e.code} '
        'message=${e.message} details=${e.details}',
      );
      rethrow;
    }
  }

  /// Marca que el cliente abrió AZUL para este viaje (retorno / resume).
  static void registrarViajePagoEnCurso(String viajeId) {
    final id = viajeId.trim();
    if (id.isEmpty) return;
    _viajePagoEnCursoId = id;
    _recargaPagoEnCursoId = null;
  }

  static void limpiarViajePagoEnCurso([String? viajeId]) {
    final id = viajeId?.trim();
    if (id == null || id.isEmpty || _viajePagoEnCursoId == id) {
      _viajePagoEnCursoId = null;
    }
  }

  static String? get viajePagoEnCursoId => _viajePagoEnCursoId;

  static String? _viajePagoEnCursoId;

  /// Taxista abrió AZUL para recarga prepago (retorno / resume → Mis pagos).
  static void registrarRecargaPagoEnCurso(String recargaId) {
    final id = recargaId.trim();
    if (id.isEmpty) return;
    _recargaPagoEnCursoId = id;
    _viajePagoEnCursoId = null;
  }

  static void limpiarRecargaPagoEnCurso([String? recargaId]) {
    final id = recargaId?.trim();
    if (id == null || id.isEmpty || _recargaPagoEnCursoId == id) {
      _recargaPagoEnCursoId = null;
    }
  }

  /// Evita reconciliar un viaje AZUL de otra cuenta tras cambiar de usuario.
  static void limpiarTodoPagoEnCursoAlCambiarCuenta() {
    _viajePagoEnCursoId = null;
    _recargaPagoEnCursoId = null;
  }

  static String? get recargaPagoEnCursoId => _recargaPagoEnCursoId;

  static String? _recargaPagoEnCursoId;

  /// Reconcilia recarga prepago taxista al volver de AZUL (acredita + desbloqueo).
  static Future<Map<String, dynamic>> verifyRecargaTaxista({
    required String recargaId,
  }) async {
    final res = await _fn.httpsCallable('azulVerifyRecargaTaxista').call(
      <String, dynamic>{'recargaId': recargaId},
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  /// Tarjeta sin cobrar → el cliente pasa a pagar en efectivo al conductor.
  static Future<void> cambiarTarjetaAEfectivo({
    required String viajeId,
  }) async {
    await _fn.httpsCallable('cambiarTarjetaAEfectivoViaje').call(
      <String, dynamic>{'viajeId': viajeId},
    );
  }
}

class AzulPaymentSessionResult {
  const AzulPaymentSessionResult({
    required this.ok,
    this.alreadyPaid = false,
    this.omitido = false,
    this.notConfigured = false,
    this.failedPrecondition = false,
    this.reused = false,
    this.viajeId,
    this.recargaId,
    this.paymentPageUrl,
    this.paymentLaunchUrl,
    this.message,
    this.useStub = false,
  });

  final bool ok;
  final bool alreadyPaid;
  final bool omitido;
  final bool notConfigured;
  final bool failedPrecondition;
  final bool reused;
  final String? viajeId;
  final String? recargaId;
  final String? paymentPageUrl;
  final String? paymentLaunchUrl;
  final String? message;
  final bool useStub;

  /// URL para abrir el pago (preferir launch sobre page legacy).
  String? get launchUrl {
    final launch = paymentLaunchUrl?.trim();
    if (launch != null && launch.isNotEmpty) return launch;
    final page = paymentPageUrl?.trim();
    if (page != null && page.isNotEmpty) return page;
    return null;
  }

  factory AzulPaymentSessionResult.fromMap(Map<String, dynamic> m) {
    return AzulPaymentSessionResult(
      ok: m['ok'] == true,
      alreadyPaid: m['alreadyPaid'] == true,
      omitido: m['omitido'] == true,
      reused: m['reused'] == true,
      viajeId: m['viajeId']?.toString(),
      recargaId: m['recargaId']?.toString(),
      paymentPageUrl: m['paymentPageUrl']?.toString(),
      paymentLaunchUrl: m['paymentLaunchUrl']?.toString(),
      message: m['message']?.toString(),
      useStub: m['useStub'] == true,
    );
  }

  factory AzulPaymentSessionResult.notConfigured({required String message}) {
    return AzulPaymentSessionResult(
      ok: false,
      notConfigured: true,
      message: message,
    );
  }

  factory AzulPaymentSessionResult.failedPrecondition({
    required String message,
    String? codigo,
  }) {
    return AzulPaymentSessionResult(
      ok: false,
      failedPrecondition: true,
      message: message,
    );
  }
}
