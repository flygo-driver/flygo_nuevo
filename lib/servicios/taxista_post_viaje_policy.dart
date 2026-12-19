import 'package:flygo_nuevo/servicios/active_trip_service.dart';
import 'package:flygo_nuevo/servicios/taxista_recibo_pendiente_store.dart';

/// Reglas híbridas post-viaje: efectivo/transfer sin cerrar = bloqueo duro;
/// otros comprobantes = cola con tope antes de otro viaje.
abstract final class TaxistaPostViajePolicy {
  TaxistaPostViajePolicy._();

  /// Con 2+ comprobantes sin cerrar flujo, no aceptar ni encolar.
  static const int kMaxComprobantesPendientesAntesDeBloquear = 2;

  static Future<TaxistaPostViajeDecision> evaluarActual() async {
    await TaxistaReciboPendienteStore.instance.hydrate();
    return evaluarDesdeEstado(
      cobroEfectivoBloqueoActivo:
          ActiveTripService.taxistaBloqueadoPorConfirmarCobroEfectivo,
      pendientes: TaxistaReciboPendienteStore.instance.pendingList,
    );
  }

  static TaxistaPostViajeDecision evaluarDesdeEstado({
    required bool cobroEfectivoBloqueoActivo,
    required List<TaxistaReciboPendiente> pendientes,
  }) {
    if (cobroEfectivoBloqueoActivo) {
      return TaxistaPostViajeDecision.bloqueado(
        TaxistaPostViajeBloqueoMotivo.cobroSinConfirmarSesion,
      );
    }
    final bool cobroManualEnCola = pendientes.any(
      (TaxistaReciboPendiente p) => p.cobroManualPendiente,
    );
    if (cobroManualPendienteEnCola(cobroManualEnCola)) {
      return TaxistaPostViajeDecision.bloqueado(
        TaxistaPostViajeBloqueoMotivo.cobroSinConfirmarComprobante,
      );
    }
    if (pendientes.length >= kMaxComprobantesPendientesAntesDeBloquear) {
      return TaxistaPostViajeDecision.bloqueado(
        TaxistaPostViajeBloqueoMotivo.comprobantesAcumulados,
      );
    }
    return const TaxistaPostViajeDecision.permitido();
  }

  static bool cobroManualPendienteEnCola(bool algunPendienteConCobroManual) =>
      algunPendienteConCobroManual;

  static String mensajeUsuario(TaxistaPostViajeBloqueoMotivo motivo) {
    switch (motivo) {
      case TaxistaPostViajeBloqueoMotivo.cobroSinConfirmarSesion:
        return 'Confirmá el cobro en efectivo o transferencia (botón «Ya cobré») '
            'en el comprobante del viaje anterior antes de tomar otro.';
      case TaxistaPostViajeBloqueoMotivo.cobroSinConfirmarComprobante:
        return 'Tenés un viaje con cobro sin confirmar. Abrí el banner verde '
            '«Ver comprobante» y cerrá el cobro antes de aceptar otro.';
      case TaxistaPostViajeBloqueoMotivo.comprobantesAcumulados:
        return 'Tenés varios comprobantes sin cerrar. Tocá el banner verde y '
            'terminá comisión/calificación antes de otro viaje.';
    }
  }
}

enum TaxistaPostViajeBloqueoMotivo {
  cobroSinConfirmarSesion,
  cobroSinConfirmarComprobante,
  comprobantesAcumulados,
}

class TaxistaPostViajeDecision {
  const TaxistaPostViajeDecision._({
    required this.permitido,
    this.motivo,
  });

  const TaxistaPostViajeDecision.permitido() : this._(permitido: true);

  const TaxistaPostViajeDecision.bloqueado(TaxistaPostViajeBloqueoMotivo motivo)
      : this._(permitido: false, motivo: motivo);

  final bool permitido;
  final TaxistaPostViajeBloqueoMotivo? motivo;
}