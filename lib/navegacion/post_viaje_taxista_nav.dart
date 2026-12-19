import 'package:flutter/material.dart';

import 'package:flygo_nuevo/pantallas/comun/factura_viaje.dart';
import 'package:flygo_nuevo/pantallas/taxista/post_viaje_taxista_flow.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:flygo_nuevo/servicios/active_trip_service.dart';
import 'package:flygo_nuevo/servicios/taxista_recibo_pendiente_store.dart';
import 'package:flygo_nuevo/utils/metodo_pago_viaje.dart';
import 'package:flygo_nuevo/servicios/navigation_service.dart';

/// Cierre post-viaje taxista: mismo orden global que cliente (comprobante → flujo).
class PostViajeTaxistaNav {
  PostViajeTaxistaNav._();

  static String? _flujoPostViajeTaxistaEnCursoViajeId;
  static final Set<String> _flujoPostViajeTaxistaCompletadoViajeIds = {};

  /// Evita doble apertura (finalize + listener) en la misma sesión.
  static bool reservarAperturaPostViaje(String viajeId, {bool forzar = false}) {
    final String id = viajeId.trim();
    if (id.isEmpty) return false;
    if (forzar) {
      _flujoPostViajeTaxistaEnCursoViajeId = id;
      return true;
    }
    if (_flujoPostViajeTaxistaEnCursoViajeId == id) return false;
    if (_flujoPostViajeTaxistaCompletadoViajeIds.contains(id)) return false;
    final String? prev = _flujoPostViajeTaxistaEnCursoViajeId;
    if (prev != null && prev.isNotEmpty && prev != id) {
      liberarReservaPostViajeTaxista(prev);
    }
    _flujoPostViajeTaxistaEnCursoViajeId = id;
    return true;
  }

  static void marcarFlujoPostViajeTaxistaCompletado(String viajeId) {
    final String id = viajeId.trim();
    if (id.isEmpty) return;
    if (_flujoPostViajeTaxistaEnCursoViajeId == id) {
      _flujoPostViajeTaxistaEnCursoViajeId = null;
    }
    _flujoPostViajeTaxistaCompletadoViajeIds.add(id);
  }

  static void liberarReservaPostViajeTaxista(String viajeId) {
    final String id = viajeId.trim();
    if (id.isEmpty) return;
    if (_flujoPostViajeTaxistaEnCursoViajeId == id) {
      _flujoPostViajeTaxistaEnCursoViajeId = null;
    }
  }

  static bool flujoPostViajeCompletadoEnSesion(String viajeId) {
    return _flujoPostViajeTaxistaCompletadoViajeIds.contains(viajeId.trim());
  }

  static String? _destinoDesdeDoc(Map<String, dynamic>? data) {
    if (data == null) return null;
    final String d =
        (data['destino'] ?? data['destinoLabel'] ?? '').toString().trim();
    return d.isEmpty ? null : d;
  }

  static Future<void> _marcarReciboPendienteSiAplica({
    required String viajeId,
    Map<String, dynamic>? viajeDataSemilla,
  }) async {
    if (flujoPostViajeCompletadoEnSesion(viajeId)) return;
    final Map<String, dynamic>? sem = viajeDataSemilla;
    final bool cobroManual = sem != null &&
        MetodoPagoViaje.taxistaDebeResolverCobroEnFactura(sem);
    await TaxistaReciboPendienteStore.instance.markPending(
      viajeId: viajeId,
      destino: _destinoDesdeDoc(sem),
      cobroManualPendiente: cobroManual,
    );
  }

  static Future<void> abrirFacturaYFlujo({
    BuildContext? context,
    required String viajeId,
    required String uidTaxista,
    Map<String, dynamic>? viajeDataSemilla,
    bool evitarOverlayViajeEnCurso = false,
    bool forzarApertura = false,
  }) async {
    if (!reservarAperturaPostViaje(viajeId, forzar: forzarApertura)) {
      debugPrint(
        '[PostViajeTaxistaNav] omitido (ya en curso o completado) viajeId=$viajeId',
      );
      if (!flujoPostViajeCompletadoEnSesion(viajeId)) {
        await _marcarReciboPendienteSiAplica(
          viajeId: viajeId,
          viajeDataSemilla: viajeDataSemilla,
        );
      }
      return;
    }
    NavigatorState? nav;
    for (int i = 0; i < 30; i++) {
      nav = _navigator(context);
      if (nav != null && nav.mounted) break;
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }
    if (nav == null || !nav.mounted) {
      debugPrint(
        '[PostViajeTaxistaNav] sin Navigator — factura no abierta viajeId=$viajeId',
      );
      liberarReservaPostViajeTaxista(viajeId);
      await _marcarReciboPendienteSiAplica(
        viajeId: viajeId,
        viajeDataSemilla: viajeDataSemilla,
      );
      await ActiveTripService.prepararSalidaTaxistaAlInicio(
        viajeIdCompletado: viajeId,
      );
      return;
    }

    if (evitarOverlayViajeEnCurso) {
      ActiveTripService.cancelarMantenimientoOverlayViaje();
      if (!ActiveTripService.taxistaBloqueadoPorConfirmarCobroEfectivo) {
        ActiveTripService.cancelarBloqueoShellTaxista();
      }
    } else {
      ActiveTripService.mantenerOverlayViajeEnShell(const Duration(minutes: 20));
    }

    final Map<String, dynamic>? sem = viajeDataSemilla ??
        await FirebaseFirestore.instance
            .collection('viajes')
            .doc(viajeId)
            .get()
            .then((s) => s.data());
    await _marcarReciboPendienteSiAplica(
      viajeId: viajeId,
      viajeDataSemilla: sem,
    );
    final bool cobroPendiente = sem != null &&
        MetodoPagoViaje.taxistaDebeResolverCobroEnFactura(sem);
    if (cobroPendiente) {
      ActiveTripService.bloquearShellTaxistaHastaCobroEfectivo(viajeId);
    }

    try {
      await FacturaViaje.mostrar(
        nav.context,
        viajeId: viajeId,
        role: 'taxista',
        // Taxista debe ver comisión/prepago y tocar Continuar (p. ej. tras bloqueo recarga).
        autoCerrarAlContinuar: false,
        viajeDataSemilla: sem,
      );
      if (!nav.mounted) {
        liberarReservaPostViajeTaxista(viajeId);
        return;
      }

      await nav.push<void>(
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => PostViajeTaxistaFlow(
            viajeId: viajeId,
            uidTaxista: uidTaxista,
            viajeDataSemilla: viajeDataSemilla,
            regresarAlPoolNormal: evitarOverlayViajeEnCurso,
          ),
        ),
      );
      marcarFlujoPostViajeTaxistaCompletado(viajeId);
      await TaxistaReciboPendienteStore.instance.clear(viajeId: viajeId);
    } catch (e, st) {
      liberarReservaPostViajeTaxista(viajeId);
      await _marcarReciboPendienteSiAplica(
        viajeId: viajeId,
        viajeDataSemilla: sem,
      );
      debugPrint('[PostViajeTaxistaNav] error abriendo flujo: $e $st');
      rethrow;
    }
  }

  static NavigatorState? _navigator(BuildContext? context) {
    final NavigatorState? fromKey = NavigationService.navigatorKey.currentState;
    if (fromKey != null && fromKey.mounted) return fromKey;
    if (context != null && context.mounted) {
      return Navigator.of(context, rootNavigator: true);
    }
    return null;
  }
}
