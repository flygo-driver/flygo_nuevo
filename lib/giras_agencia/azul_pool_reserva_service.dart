import 'package:cloud_functions/cloud_functions.dart';
import 'package:url_launcher/url_launcher.dart';

/// Cliente → AZUL para reserva asiento pool/gira.
class AzulPoolReservaService {
  AzulPoolReservaService._();

  static FirebaseFunctions get _fn =>
      FirebaseFunctions.instanceFor(region: 'us-central1');

  static String? _poolPagoEnCursoId;
  static String? _reservaPagoEnCursoId;

  static void registrarPagoEnCurso({
    required String poolId,
    required String reservaId,
  }) {
    _poolPagoEnCursoId = poolId.trim();
    _reservaPagoEnCursoId = reservaId.trim();
  }

  static void limpiarPagoEnCurso() {
    _poolPagoEnCursoId = null;
    _reservaPagoEnCursoId = null;
  }

  static String? get poolPagoEnCursoId => _poolPagoEnCursoId;
  static String? get reservaPagoEnCursoId => _reservaPagoEnCursoId;

  static const String paymentLaunchBaseUrl =
      'https://us-central1-flygo-rd.cloudfunctions.net/azulPaymentLaunch';

  static String launchUrlDesdeOrderId(String azulOrderId) {
    final order = azulOrderId.trim();
    if (order.isEmpty) return '';
    return '$paymentLaunchBaseUrl?order=${Uri.encodeComponent(order)}';
  }

  static Future<AzulPoolReservaSessionResult> createSession({
    required String poolId,
    required String reservaId,
  }) async {
    try {
      final res = await _fn.httpsCallable('azulCreatePoolReservaPaymentSession').call(
        <String, dynamic>{
          'poolId': poolId.trim(),
          'reservaId': reservaId.trim(),
        },
      );
      return AzulPoolReservaSessionResult.fromMap(
        Map<String, dynamic>.from(res.data as Map),
      );
    } on FirebaseFunctionsException catch (e) {
      if (e.code == 'failed-precondition' &&
          (e.message ?? '').contains('AZUL_NOT_CONFIGURED')) {
        return AzulPoolReservaSessionResult.notConfigured(
          message: e.message ?? 'AZUL no configurado',
        );
      }
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> verifyPayment({
    required String poolId,
    required String reservaId,
  }) async {
    final res = await _fn.httpsCallable('azulVerifyPoolReservaPayment').call(
      <String, dynamic>{
        'poolId': poolId.trim(),
        'reservaId': reservaId.trim(),
      },
    );
    return Map<String, dynamic>.from(res.data as Map);
  }

  static Future<bool> abrirLaunchUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}

class AzulPoolReservaSessionResult {
  const AzulPoolReservaSessionResult({
    required this.ok,
    this.omitido = false,
    this.notConfigured = false,
    this.alreadyPaid = false,
    this.poolId,
    this.reservaId,
    this.azulOrderId,
    this.paymentLaunchUrl,
    this.message,
  });

  final bool ok;
  final bool omitido;
  final bool notConfigured;
  final bool alreadyPaid;
  final String? poolId;
  final String? reservaId;
  final String? azulOrderId;
  final String? paymentLaunchUrl;
  final String? message;

  factory AzulPoolReservaSessionResult.fromMap(Map<String, dynamic> m) {
    final launch = (m['paymentLaunchUrl'] ?? m['paymentPageUrl'] ?? '')
        .toString()
        .trim();
    final order = (m['azulOrderId'] ?? '').toString().trim();
    final resolvedLaunch = launch.isNotEmpty
        ? launch
        : order.isNotEmpty
            ? AzulPoolReservaService.launchUrlDesdeOrderId(order)
            : '';
    return AzulPoolReservaSessionResult(
      ok: m['ok'] == true,
      omitido: m['omitido'] == true,
      alreadyPaid: m['alreadyPaid'] == true,
      poolId: m['poolId']?.toString(),
      reservaId: m['reservaId']?.toString(),
      azulOrderId: order.isNotEmpty ? order : null,
      paymentLaunchUrl: resolvedLaunch.isNotEmpty ? resolvedLaunch : null,
      message: m['message']?.toString(),
    );
  }

  factory AzulPoolReservaSessionResult.notConfigured({String? message}) {
    return AzulPoolReservaSessionResult(
      ok: false,
      notConfigured: true,
      message: message,
    );
  }
}