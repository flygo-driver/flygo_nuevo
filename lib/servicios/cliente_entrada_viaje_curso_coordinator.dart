// ignore_for_file: avoid_print

import 'package:flutter/material.dart';

import 'package:flygo_nuevo/servicios/active_trip_service.dart';
import 'package:flygo_nuevo/servicios/cliente_modo_viaje_policy.dart';
import 'package:flygo_nuevo/servicios/cliente_shell_nav_bridge.dart';
import 'package:flygo_nuevo/servicios/navigation_service.dart';
import 'package:flygo_nuevo/utils/trip_publish_windows.dart';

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

  /// Recogida + tab: misma regla que [TripPublishWindows.clienteDebeAbrirOverlayTrasConfirmar].
  static bool debeAbrirOverlayTrasCrearConPickup({
    required bool viajeOverlayInmediato,
    required bool viajeInmediato,
    required DateTime fechaHoraPickup,
    String tipoServicio = 'normal',
  }) {
    if (!debeAbrirOverlayTrasCrear(
      viajeOverlayInmediato: viajeOverlayInmediato,
      viajeInmediato: viajeInmediato,
    )) {
      return false;
    }
    final DateTime nowUtc = DateTime.now().toUtc();
    final bool tabAhora = viajeOverlayInmediato && !viajeInmediato;
    return TripPublishWindows.clienteDebeAbrirOverlayTrasConfirmar(
      pickupUtc: fechaHoraPickup.toUtc(),
      nowUtc: nowUtc,
      tabAhora: tabAhora,
      tipoServicio: tipoServicio,
    );
  }

  /// Sembrar estado **sincrónico** (solo uso interno del coordinador).
  static void sembrarTrasCrearViaje(
    String viajeId, {
    Map<String, dynamic>? docHint,
  }) {
    ActiveTripService.clientePrepararEntradaViajeEnCursoTrasConfirmar(
      viajeId,
      docHint: docHint,
    );
  }

  /// Reserva/programado: pantalla de espera, sin overlay operativo.
  static void prepararReservaTrasCrear({
    required String viajeId,
    required Map<String, dynamic> docHint,
  }) {
    ActiveTripService.liberarReservaProgramadaLejanaEnHome(
      viajeId: viajeId,
      docHint: docHint,
      salidaReservaExplicita: true,
    );
  }

  /// Pool abierto en reserva → overlay operativo (Fase D / confirmación programada).
  static Future<void> abrirOverlaySiPolicyOperativo({
    required String viajeId,
    required Map<String, dynamic> viajeDoc,
    String? uidCliente,
    NavigatorState? preNav,
  }) async {
    final bool operativo = ClienteModoViajePolicy.debeMostrarOverlayOperativo(
      viajeDoc: viajeDoc,
      uidCliente: uidCliente,
    );
    if (!operativo) return;
    sembrarTrasCrearViaje(viajeId, docHint: viajeDoc);
    ActiveTripService.cancelarForzarInicioClienteShell();
    await NavigationService.clearAndGoViajeEnCursoCliente(
      preNav: preNav,
      forzarReabrir: true,
    );
  }

  /// Abre overlay de viaje en curso (tab inicio + pantalla completa).
  static Future<void> abrirTrasConfirmarInmediato({
    required String viajeId,
    required DateTime fechaHoraPickup,
    NavigatorState? preNav,
    NavigatorState? preNavRaiz,
    bool sembrarEstado = false,
  }) {
    if (sembrarEstado) {
      sembrarTrasCrearViaje(viajeId);
    }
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
    Map<String, dynamic>? docHintTrasCrear,
  }) async {
    final bool abrirViajeEnCurso = debeAbrirOverlayTrasCrearConPickup(
      viajeOverlayInmediato: viajeOverlayInmediato,
      viajeInmediato: viajeInmediato,
      fechaHoraPickup: fechaHoraPickup,
      tipoServicio: tipoServicio,
    );

    if (abrirViajeEnCurso) {
      sembrarTrasCrearViaje(viajeId, docHint: docHintTrasCrear);
    } else if (docHintTrasCrear != null && docHintTrasCrear.isNotEmpty) {
      prepararReservaTrasCrear(viajeId: viajeId, docHint: docHintTrasCrear);
    }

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
        sembrarEstado: false,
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