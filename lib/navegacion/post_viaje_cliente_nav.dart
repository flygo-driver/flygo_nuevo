import 'package:flutter/material.dart';
import 'package:flygo_nuevo/pantallas/cliente/post_viaje_cliente_flow.dart';
import 'package:flygo_nuevo/pantallas/comun/factura_viaje.dart';
import 'package:flygo_nuevo/servicios/active_trip_service.dart';
import 'package:flygo_nuevo/servicios/corporativo_taxista_service.dart';
import 'package:flygo_nuevo/servicios/navigation_service.dart';
import 'package:flygo_nuevo/servicios/cliente_recibo_pendiente_store.dart';

/// Cierre post-viaje del cliente: mismo orden que el taxista (comprobante → flujo).
class PostViajeClienteNav {
  PostViajeClienteNav._();

  /// Viajes con el cierre ya abierto. El listener y la pantalla del viaje pueden
  /// disparar a la vez y sus chequeos de supresión son `async`: sin este candado
  /// síncrono se apilaban dos facturas y la de abajo quedaba sin salida.
  static final Set<String> _cierreEnCurso = <String>{};

  /// Evita apilar comprobante Bola encima de [FacturaViaje] del mismo viaje espejo.
  static bool cierreEnCursoParaViaje(String viajeId) {
    final String id = viajeId.trim();
    if (id.isEmpty) return false;
    return _cierreEnCurso.contains(id);
  }

  /// Comprobante formal [FacturaViaje] y luego recibo + calificación.
  /// `true` si se abrió la factura; `false` si no hubo navigator o se omitió.
  static Future<bool> abrirFacturaYFlujo({
    BuildContext? context,
    required String viajeId,
    Map<String, dynamic>? viajeDataSemilla,
  }) async {
    final String id = viajeId.trim();
    if (id.isEmpty) return false;

    NavigatorState? nav;
    for (int i = 0; i < 12; i++) {
      nav = _navigator(context);
      if (nav != null && nav.mounted) break;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (nav == null || !nav.mounted) return false;

    if (await CorporativoTaxistaService.debeOcultarEnAppClientePorId(
      viajeId,
      semilla: viajeDataSemilla,
    )) {
      return false;
    }

    if (!_cierreEnCurso.add(id)) return false;
    try {
      // Mismo criterio que taxista: quitar overlay ANTES de factura/post-viaje.
      ActiveTripService.prepararSalidaClientePostViaje(viajeId: viajeId);

      if (!nav.mounted) return false;

      await FacturaViaje.mostrar(
        nav.context,
        viajeId: viajeId,
        role: 'cliente',
        autoCerrarAlContinuar: true,
        viajeDataSemilla: viajeDataSemilla,
      );
      await ClienteReciboPendienteStore.instance.clear(viajeId: viajeId);
      if (!nav.mounted) return false;

      await nav.push<void>(
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => PostViajeClienteFlow(
            viajeId: viajeId,
            viajeDataSemilla: viajeDataSemilla,
          ),
        ),
      );
      return true;
    } finally {
      _cierreEnCurso.remove(id);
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
