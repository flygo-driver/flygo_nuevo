import 'dart:async';

import 'package:flygo_nuevo/app_flavor.dart';
import 'package:flygo_nuevo/servicios/notification_service.dart';
import 'package:flygo_nuevo/servicios/push_service.dart';
import 'package:flygo_nuevo/servicios/roles_service.dart';
import 'package:flygo_nuevo/servicios/rai_modo_sesion_service.dart';

/// Sesión activa pasajero vs conductor (app Play unificada `com.flygo.rd2`).
/// El timbre del pool **solo** suena con sesión conductor explícita (opt-in).
abstract final class PoolTimbreSessionGuard {
  static bool _conductorSesionActiva = false;
  static bool _pantallaPoolTurismoAbierta = false;
  static bool _tableroBolaAbierto = false;
  static bool _pestanaCompartidosBolaAbierta = false;

  /// APK conductor: siempre puede sonar. Play unificada: solo con shell taxista abierto.
  static bool get timbrePoolPermitido {
    if (isClienteFlavor) return false;
    if (isConductorFlavor) return true;
    return _conductorSesionActiva;
  }

  /// Timbre in-app pool turístico: solo con [PoolTurismoTaxista] abierta.
  static bool get timbreTurismoPoolPermitido =>
      timbrePoolPermitido && _pantallaPoolTurismoAbierta;

  /// Timbre in-app Bola: tablero mapa o pestaña COMPARTIDOS del pool (no en otras pestañas).
  static bool get timbreBolaPoolPermitido =>
      timbrePoolPermitido &&
      (_tableroBolaAbierto || _pestanaCompartidosBolaAbierta);

  static void marcarPoolTurismoAbierto(bool abierto) {
    _pantallaPoolTurismoAbierta = abierto;
  }

  static void marcarTableroBolaAbierto(bool abierto) {
    _tableroBolaAbierto = abierto;
  }

  static void marcarPestanaCompartidosBolaAbierta(bool abierta) {
    _pestanaCompartidosBolaAbierta = abierta;
  }

  static bool get debeSuprimirPoolTimbre => !timbrePoolPermitido;

  static void activarSesionPasajero() {
    _conductorSesionActiva = false;
    _pantallaPoolTurismoAbierta = false;
    _tableroBolaAbierto = false;
    _pestanaCompartidosBolaAbierta = false;
    NotificationService.I.suprimirTimbrePoolCliente(
      duracion: const Duration(hours: 8),
    );
    unawaited(PushService.refreshForegroundPresentationOptions());
    unawaited(NotificationService.I.stopTimbre());
  }

  static void activarSesionConductor() {
    _conductorSesionActiva = true;
    NotificationService.I.reanudarTimbrePoolTrasSesionConductor();
    unawaited(PushService.refreshForegroundPresentationOptions());
  }

  static Future<void> sincronizarRol(String uid) async {
    await RaiModoSesionService.initParaUsuario(uid);
    final String? rol = await RolesService.getRol(uid);
    if (rol == Roles.cliente) {
      activarSesionPasajero();
    } else if (rol == Roles.taxista) {
      if (RaiModoSesionService.enModoPasajero) {
        activarSesionPasajero();
      } else {
        activarSesionConductor();
      }
    }
  }
}
