import 'package:flutter/material.dart';

import 'package:flygo_nuevo/pantallas/comun/factura_viaje.dart';
import 'package:flygo_nuevo/pantallas/taxista/post_viaje_taxista_flow.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:flygo_nuevo/servicios/active_trip_service.dart';
import 'package:flygo_nuevo/utils/metodo_pago_viaje.dart';
import 'package:flygo_nuevo/utils/precio_viaje_doc.dart';
import 'package:flygo_nuevo/servicios/navigation_service.dart';

/// Cierre post-viaje taxista: mismo orden global que cliente (comprobante → flujo).
class PostViajeTaxistaNav {
  PostViajeTaxistaNav._();

  static Future<void> abrirFacturaYFlujo({
    BuildContext? context,
    required String viajeId,
    required String uidTaxista,
    Map<String, dynamic>? viajeDataSemilla,
    bool evitarOverlayViajeEnCurso = false,
  }) async {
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
      return;
    }

    if (evitarOverlayViajeEnCurso) {
      ActiveTripService.cancelarMantenimientoOverlayViaje();
      ActiveTripService.cancelarBloqueoShellTaxista();
    } else {
      ActiveTripService.mantenerOverlayViajeEnShell(const Duration(minutes: 20));
    }

    final Map<String, dynamic>? sem = viajeDataSemilla ??
        await FirebaseFirestore.instance
            .collection('viajes')
            .doc(viajeId)
            .get()
            .then((s) => s.data());
    final bool cobroPendiente = sem != null &&
        MetodoPagoViaje.taxistaDebeResolverCobroEnFactura(sem);
    if (cobroPendiente) {
      ActiveTripService.bloquearShellTaxistaHastaCobroEfectivo(viajeId);
    }

    await FacturaViaje.mostrar(
      nav.context,
      viajeId: viajeId,
      role: 'taxista',
      autoCerrarAlContinuar: true,
      viajeDataSemilla: sem,
    );
    if (!nav.mounted) return;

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
