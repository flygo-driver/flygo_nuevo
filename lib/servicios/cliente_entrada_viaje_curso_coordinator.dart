// ignore_for_file: avoid_print

import 'package:flutter/material.dart';

import 'package:flygo_nuevo/servicios/active_trip_service.dart';
import 'package:flygo_nuevo/servicios/cliente_shell_nav_bridge.dart';
import 'package:flygo_nuevo/servicios/navigation_service.dart';

/// **Único punto de entrada** cliente: confirmar viaje «ahora» → [ViajeEnCursoCliente].
///
/// Centraliza sembrado de overlay + navegación para que ajustes de sheet/mapa/cámara
/// no vuelvan a romper este flujo.
///
/// **NO cambiar la rama sin** `test/navegacion_viaje_test.dart` en verde.
/// Ver `docs/NAVEGACION_CLIENTE_ESTANDAR.md` § Creación de viaje.
abstract final class ClienteEntradaViajeCursoCoordinator {
  ClienteEntradaViajeCursoCoordinator._();

  /// Sembrar overlay solo cuando la confirmación abre viaje en curso (no reserva lejana).
  static bool debeSembrarTrasCrear({
    required bool viajeOverlayInmediato,
    required bool viajeInmediato,
  }) =>
      debeAbrirOverlayTrasCrear(
        viajeOverlayInmediato: viajeOverlayInmediato,
        viajeInmediato: viajeInmediato,
      );

  /// `true` → overlay vía [abrirTrasConfirmarInmediato]; `false` → reserva/programado.
  ///
  /// La pantalla debe pasar `viajeOverlayInmediato = tabAhora || viajeInmediato`
  /// (regla v1.0.19). [viajeInmediato] extra por defensa si olvidan armar el flag.
  static bool debeAbrirOverlayTrasCrear({
    required bool viajeOverlayInmediato,
    bool viajeInmediato = false,
  }) =>
      viajeOverlayInmediato || viajeInmediato;

  /// Sembrar estado **sincrónico** justo tras `crearViajePendiente` (antes de más `await`).
  static void sembrarTrasCrearViaje(String viajeId) {
    ActiveTripService.clientePrepararEntradaViajeEnCursoTrasConfirmar(viajeId);
  }

  /// Abre overlay de viaje en curso (tab inicio + pantalla completa).
  static Future<void> abrirTrasConfirmarInmediato({
    required String viajeId,
    required DateTime fechaHoraPickup,
    NavigatorState? preNav,
    NavigatorState? preNavRaiz,
  }) {
    sembrarTrasCrearViaje(viajeId);
    return NavigationService.navegarTrasConfirmarViajeInmediatoCliente(
      viajeId: viajeId,
      fechaHoraPickup: fechaHoraPickup,
      preNav: preNav,
      preNavRaiz: preNavRaiz,
    );
  }

  /// Tras `crearViajePendiente` OK: misma secuencia blindada (sembrar → navegar → limpiar tab).
  ///
  /// [viajeOverlayInmediato] y [viajeInmediato] los calcula la pantalla con
  /// [TripPublishWindows] **antes** de crear el doc (no re-calcular aquí).
  static Future<void> completarTrasCrearViaje({
    required String viajeId,
    required DateTime fechaHoraPickup,
    required bool viajeOverlayInmediato,
    required bool viajeInmediato,
    String tipoServicio = 'normal',
    NavigatorState? preNav,
    NavigatorState? preNavRaiz,
  }) async {
    if (debeSembrarTrasCrear(
      viajeOverlayInmediato: viajeOverlayInmediato,
      viajeInmediato: viajeInmediato,
    )) {
      sembrarTrasCrearViaje(viajeId);
    }

    final bool abrirViajeEnCurso = debeAbrirOverlayTrasCrear(
      viajeOverlayInmediato: viajeOverlayInmediato,
      viajeInmediato: viajeInmediato,
    );

    /// Overlay + pop del formulario **antes** de awaits de navegación: si no,
    /// [ProgramarViaje] tapa el shell con el spinner y parece «cargando en home».
    if (abrirViajeEnCurso) {
      ClienteShellNavBridge.mostrarViajeEnCursoEnShell();
      ActiveTripService.notificarRebuildShell();
      limpiarPilaTabTrasCrear(
        tabNav: preNav,
        abrioViajeEnCurso: true,
      );
    }

    if (abrirViajeEnCurso) {
      await abrirTrasConfirmarInmediato(
        viajeId: viajeId,
        fechaHoraPickup: fechaHoraPickup,
        preNav: preNav,
        preNavRaiz: preNavRaiz,
      );
    } else {
      await NavigationService.navegarTrasCrearViajeCliente(
        viajeId: viajeId,
        fechaHoraPickup: fechaHoraPickup,
        tipoServicio: tipoServicio,
        preNav: preNav,
        preNavRaiz: preNavRaiz,
      );
      limpiarPilaTabTrasCrear(
        tabNav: preNav,
        abrioViajeEnCurso: false,
      );
    }

    if (abrirViajeEnCurso) {
      ClienteShellNavBridge.mostrarViajeEnCursoEnShell();
      ActiveTripService.notificarRebuildShell();
    }
  }

  /// Vacía el tab de solicitud tras confirmar (ProgramarViaje no puede quedar encima del overlay).
  static void limpiarPilaTabTrasCrear({
    NavigatorState? tabNav,
    required bool abrioViajeEnCurso,
  }) {
    if (!abrioViajeEnCurso) {
      if (tabNav == null || !tabNav.mounted || !tabNav.canPop()) return;
      tabNav.popUntil((Route<dynamic> route) => route.isFirst);
      ActiveTripService.notificarRebuildShell();
      return;
    }
    if (tabNav != null && tabNav.mounted && tabNav.canPop()) {
      tabNav.popUntil((Route<dynamic> route) => route.isFirst);
    }
    ClienteShellNavBridge.popAllTabRoutes();
    ActiveTripService.notificarRebuildShell();
  }
}