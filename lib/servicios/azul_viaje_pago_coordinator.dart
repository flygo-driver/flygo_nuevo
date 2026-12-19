import 'package:flutter/foundation.dart';

import 'package:flygo_nuevo/servicios/azul_viaje_pago_policy.dart';
import 'package:flygo_nuevo/servicios/pagos/azul_payment_service.dart';
import 'package:flygo_nuevo/utils/pago_tarjeta_cliente_gate.dart';

/// Único punto de orquestación AZUL **viaje** (createSession / verify / memoria sesión).
///
/// UI y deep links deben preferir esto sobre llamar [AzulPaymentService] sueltos.
abstract final class AzulViajePagoCoordinator {
  AzulViajePagoCoordinator._();

  static void limpiarTrasCambioCuenta() {
    AzulPaymentService.limpiarTodoPagoEnCursoAlCambiarCuenta();
  }

  static void limpiarTrasCaptura(String viajeId) {
    AzulPaymentService.limpiarViajePagoEnCurso(viajeId);
  }

  static void registrarIdaAPasarela(String viajeId) {
    AzulPaymentService.registrarViajePagoEnCurso(viajeId);
  }

  /// Poll servidor y alinea `viaje.estadoPago` si `pagos_azul` ya está captured.
  static Future<AzulReconciliarViajeResult> reconciliarViaje(String viajeId) async {
    final id = viajeId.trim();
    if (id.isEmpty) {
      return const AzulReconciliarViajeResult(omitido: true);
    }
    try {
      final Map<String, dynamic> res =
          await AzulPaymentService.verifyPayment(viajeId: id);
      if (kDebugMode) {
        debugPrint('[AzulViajePagoCoordinator] reconcile viajeId=$id res=$res');
      }
      final capturado = AzulViajePagoPolicy.respuestaVerifyIndicaCaptura(res);
      if (capturado) {
        limpiarTrasCaptura(id);
      }
      return AzulReconciliarViajeResult(
        capturado: capturado,
        omitido: res['omitido'] == true,
        datos: res,
      );
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('[AzulViajePagoCoordinator] reconcile error $e\n$st');
      }
      return AzulReconciliarViajeResult(error: e);
    }
  }

  /// Verify previo + createSession; respeta [AzulViajePagoPolicy.permiteNuevaSesionPasarela].
  static Future<AzulIniciarPagoViajeResult> iniciarPagoViaje({
    required String viajeId,
    required Map<String, dynamic> viajeData,
    required bool confirmadoLocalTrasVerify,
  }) async {
    final id = viajeId.trim();
    if (!AzulViajePagoPolicy.permiteNuevaSesionPasarela(
      viajeData: viajeData,
      confirmadoLocalTrasVerify: confirmadoLocalTrasVerify,
    )) {
      return AzulIniciarPagoViajeResult.yaPagado(
        mensaje: AzulViajePagoPolicy.mensajeCobroYaConfirmado(),
      );
    }
    if (!PagoTarjetaClienteGate.cobroHabilitado) {
      return AzulIniciarPagoViajeResult.bloqueadoSesion();
    }

    final pre = await reconciliarViaje(id);
    if (pre.capturado) {
      return AzulIniciarPagoViajeResult.yaPagado(
        mensaje: AzulViajePagoPolicy.mensajeCobroYaConfirmado(yaEstabaEnServidor: true),
      );
    }

    try {
      final session = await AzulPaymentService.createSession(viajeId: id);
      AzulPaymentService.logSessionResult('coordinator.iniciarPago', session);
      if (session.alreadyPaid) {
        limpiarTrasCaptura(id);
        return AzulIniciarPagoViajeResult.yaPagado(
          mensaje: AzulViajePagoPolicy.mensajeCobroYaConfirmado(yaEstabaEnServidor: true),
        );
      }
      if (session.omitido) {
        return AzulIniciarPagoViajeResult.omitido();
      }
      if (session.notConfigured) {
        return AzulIniciarPagoViajeResult.noConfigurado(session.message);
      }
      final url = session.launchUrl ?? '';
      if (url.isEmpty) {
        if (session.ok) {
          final post = await reconciliarViaje(id);
          if (post.capturado) {
            return AzulIniciarPagoViajeResult.yaPagado(
              mensaje: AzulViajePagoPolicy.mensajeCobroYaConfirmado(yaEstabaEnServidor: true),
            );
          }
        }
        return AzulIniciarPagoViajeResult.sinUrlLanzamiento();
      }
      return AzulIniciarPagoViajeResult.listoParaPasarela(
        launchUrl: url,
        useStub: session.useStub,
      );
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('[AzulViajePagoCoordinator] iniciarPago error $e\n$st');
      }
      return AzulIniciarPagoViajeResult.error(e);
    }
  }
}

class AzulReconciliarViajeResult {
  const AzulReconciliarViajeResult({
    this.capturado = false,
    this.omitido = false,
    this.datos,
    this.error,
  });

  final bool capturado;
  final bool omitido;
  final Map<String, dynamic>? datos;
  final Object? error;
}

class AzulIniciarPagoViajeResult {
  const AzulIniciarPagoViajeResult._({
    required this.tipo,
    this.launchUrl,
    this.useStub = false,
    this.mensaje,
    this.error,
  });

  final AzulIniciarPagoViajeTipo tipo;
  final String? launchUrl;
  final bool useStub;
  final String? mensaje;
  final Object? error;

  factory AzulIniciarPagoViajeResult.yaPagado({required String mensaje}) {
    return AzulIniciarPagoViajeResult._(
      tipo: AzulIniciarPagoViajeTipo.yaPagado,
      mensaje: mensaje,
    );
  }

  factory AzulIniciarPagoViajeResult.bloqueadoSesion() {
    return const AzulIniciarPagoViajeResult._(
      tipo: AzulIniciarPagoViajeTipo.bloqueadoSesion,
    );
  }

  factory AzulIniciarPagoViajeResult.omitido() {
    return const AzulIniciarPagoViajeResult._(
      tipo: AzulIniciarPagoViajeTipo.omitido,
    );
  }

  factory AzulIniciarPagoViajeResult.noConfigurado(String? mensaje) {
    return AzulIniciarPagoViajeResult._(
      tipo: AzulIniciarPagoViajeTipo.noConfigurado,
      mensaje: mensaje,
    );
  }

  factory AzulIniciarPagoViajeResult.sinUrlLanzamiento() {
    return const AzulIniciarPagoViajeResult._(
      tipo: AzulIniciarPagoViajeTipo.sinUrl,
    );
  }

  factory AzulIniciarPagoViajeResult.listoParaPasarela({
    required String launchUrl,
    required bool useStub,
  }) {
    return AzulIniciarPagoViajeResult._(
      tipo: AzulIniciarPagoViajeTipo.listoPasarela,
      launchUrl: launchUrl,
      useStub: useStub,
    );
  }

  factory AzulIniciarPagoViajeResult.error(Object e) {
    return AzulIniciarPagoViajeResult._(
      tipo: AzulIniciarPagoViajeTipo.error,
      error: e,
    );
  }
}

enum AzulIniciarPagoViajeTipo {
  yaPagado,
  bloqueadoSesion,
  omitido,
  noConfigurado,
  sinUrl,
  listoPasarela,
  error,
}