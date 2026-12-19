import 'package:flygo_nuevo/utils/metodo_pago_viaje.dart';

/// Fase de cobro AZUL para un viaje (solo lectura de documento + sesión UI).
enum AzulViajeCobroFase {
  /// No es método tarjeta.
  noAplica,

  /// `estadoPago` / `payment.status` ya confirman captura.
  capturado,

  /// Flag remoto o validación: esta sesión no puede abrir pasarela.
  bloqueadoSesion,

  /// Tarjeta declinada / failed en doc.
  rechazado,

  /// Pendiente de cobro (puede reconciliar o abrir sesión si sesión lo permite).
  pendiente,
}

/// Cerebro único: **cuándo** cobrar, verificar o bloquear doble cobro (dinero).
///
/// No llama red ni Firestore. Ver contrato `docs/AZUL_VIAJE_PAGO_CONTRATO.md`.
abstract final class AzulViajePagoPolicy {
  AzulViajePagoPolicy._();

  static bool esViajeTarjeta(Map<String, dynamic> viajeData) =>
      MetodoPagoViaje.esTarjeta(viajeData['metodoPago']?.toString());

  static bool capturadoEnDocumento(Map<String, dynamic> viajeData) =>
      MetodoPagoViaje.tarjetaPagadoVerificado(viajeData);

  static bool rechazadoEnDocumento(Map<String, dynamic> viajeData) =>
      MetodoPagoViaje.tarjetaPagoFallido(viajeData);

  /// UI puede ocultar botón cobro (doc o confirmación optimista post-verify).
  static bool capturadoParaUi(
    Map<String, dynamic> viajeData, {
    required bool confirmadoLocalTrasVerify,
  }) =>
      capturadoEnDocumento(viajeData) || confirmadoLocalTrasVerify;

  static AzulViajeCobroFase fase({
    required Map<String, dynamic> viajeData,
    required bool cobroSesionHabilitado,
    required bool confirmadoLocalTrasVerify,
  }) {
    if (!esViajeTarjeta(viajeData)) return AzulViajeCobroFase.noAplica;
    if (capturadoParaUi(viajeData, confirmadoLocalTrasVerify: confirmadoLocalTrasVerify)) {
      return AzulViajeCobroFase.capturado;
    }
    if (rechazadoEnDocumento(viajeData)) return AzulViajeCobroFase.rechazado;
    if (!cobroSesionHabilitado) return AzulViajeCobroFase.bloqueadoSesion;
    return AzulViajeCobroFase.pendiente;
  }

  /// **Nunca** abrir pasarela si ya capturado (regla de oro anti doble cobro).
  static bool permiteNuevaSesionPasarela({
    required Map<String, dynamic> viajeData,
    required bool confirmadoLocalTrasVerify,
  }) {
    if (!esViajeTarjeta(viajeData)) return false;
    return !capturadoParaUi(
      viajeData,
      confirmadoLocalTrasVerify: confirmadoLocalTrasVerify,
    );
  }

  static bool debeMostrarBotonCobro({
    required Map<String, dynamic> viajeData,
    required bool cobroSesionHabilitado,
    required bool confirmadoLocalTrasVerify,
  }) {
    return fase(
          viajeData: viajeData,
          cobroSesionHabilitado: cobroSesionHabilitado,
          confirmadoLocalTrasVerify: confirmadoLocalTrasVerify,
        ) ==
        AzulViajeCobroFase.pendiente;
  }

  static bool debeReconciliarAlResume({
    required String viajeId,
    required Map<String, dynamic> viajeData,
    required String? viajePagoEnCursoId,
    required bool confirmadoLocalTrasVerify,
    required bool reconciliacionEnCurso,
  }) {
    if (reconciliacionEnCurso) return false;
    if (!esViajeTarjeta(viajeData)) return false;
    if (capturadoParaUi(viajeData, confirmadoLocalTrasVerify: confirmadoLocalTrasVerify)) {
      return false;
    }
    final id = viajeId.trim();
    if (id.isEmpty) return false;
    final enCurso = (viajePagoEnCursoId ?? '').trim();
    if (enCurso == id) return true;
    // AppLifecycle resumed tras AZUL sin deep link.
    return true;
  }

  static bool respuestaVerifyIndicaCaptura(Map<String, dynamic>? data) {
    if (data == null || data.isEmpty) return false;
    if (data['omitido'] == true) return false;
    if (data['captured'] == true || data['reconciled'] == true) return true;
    return data['estadoPago']?.toString().trim().toLowerCase() == 'verificado';
  }

  static bool respuestaCreateSessionYaPagada(Map<String, dynamic> sessionFields) {
    return sessionFields['alreadyPaid'] == true;
  }

  static String mensajeCobroYaConfirmado({bool yaEstabaEnServidor = false}) {
    if (yaEstabaEnServidor) {
      return 'El pago con tarjeta ya estaba confirmado. No hace falta cobrar de nuevo.';
    }
    return 'Pago con tarjeta confirmado.';
  }
}