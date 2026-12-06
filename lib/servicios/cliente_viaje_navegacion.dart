import 'package:flutter/material.dart';

import 'package:flygo_nuevo/pantallas/corporativo/corporativo_hub_page.dart';
import 'package:flygo_nuevo/servicios/cliente_programar_entrada_perf.dart';
import 'package:flygo_nuevo/servicios/cliente_viaje_activo_gate.dart';
import 'package:flygo_nuevo/servicios/cliente_verificacion_identidad_service.dart';
import 'package:flygo_nuevo/servicios/navigation_service.dart';

/// Navegación a flujos de pedir viaje con verificación de identidad si corresponde.
abstract final class ClienteViajeNavegacion {
  ClienteViajeNavegacion._();

  static Future<void> pushTrasVerificacion(
    BuildContext context,
    Widget page,
  ) async {
    ClienteProgramarEntradaPerf.iniciar();
    ClienteProgramarEntradaPerf.marca('inicio_push');
    final ok =
        await ClienteVerificacionIdentidadService.ensureVerificadoOMostrar(
      context,
    );
    ClienteProgramarEntradaPerf.marca('identidad');
    if (!ok || !context.mounted) {
      ClienteProgramarEntradaPerf.cerrar(nota: 'identidad_pendiente');
      return;
    }
    if (!await ClienteViajeActivoGate.intentarFlujoNuevoViaje(context)) {
      ClienteProgramarEntradaPerf.cerrar(nota: 'viaje_activo');
      return;
    }
    ClienteProgramarEntradaPerf.marca('gate_ok');
    if (!context.mounted) {
      ClienteProgramarEntradaPerf.cerrar(nota: 'unmounted');
      return;
    }
    ClienteProgramarEntradaPerf.marca('antes_push_ruta');
    await NavigationService.pushEnTabShell(context, page);
    ClienteProgramarEntradaPerf.marca('despues_push_ruta');
    ClienteProgramarEntradaPerf.cerrar(nota: 'programar_en_pila');
  }

  /// Hub corporativo a pantalla completa: oculta la barra del [ClienteShell].
  static Future<void> pushCorporativoHub(BuildContext context) async {
    final ok =
        await ClienteVerificacionIdentidadService.ensureVerificadoOMostrar(
      context,
    );
    if (!ok || !context.mounted) return;
    await NavigationService.pushModuloConBarraPropia(
      context,
      const CorporativoHubPage(),
    );
  }
}
