import 'package:flutter/foundation.dart';

import 'package:flygo_nuevo/servicios/corporativo_compartido_policy.dart';

/// Acción de navegación recomendada (Fase 1: solo contrato; wiring en fases siguientes).
enum AccionNavegacionCorporativoCompartido {
  ninguna,
  abrirRutaCorporativa,
  encolarRutaCorporativa,
  irMisRutasCorporativas,
  permanecerEnPool,
  mostrarMensajeBloqueo,
}

@immutable
class CorporativoCompartidoPlan {
  const CorporativoCompartidoPlan({
    required this.modo,
    required this.accion,
    this.viajeCorporativoId = '',
    this.mensajeUsuario = '',
    this.motivoBloqueo = '',
  });

  final ModoCorporativoCompartido modo;
  final AccionNavegacionCorporativoCompartido accion;
  final String viajeCorporativoId;
  final String mensajeUsuario;
  final String motivoBloqueo;
}

/// Único punto de decisión post-acción / auto-abrir (Fase 1: plan sin `Navigator`).
abstract final class CorporativoCompartidoCoordinator {
  CorporativoCompartidoCoordinator._();

  /// Resuelve modo + acción. El caller ejecuta la acción (p. ej. `NavigationService`).
  static CorporativoCompartidoPlan planificar(CorporativoCompartidoContext ctx) {
    final CorporativoCompartidoPolicyResult policy =
        CorporativoCompartidoPolicy.resolver(ctx);

    switch (policy.modo) {
      case ModoCorporativoCompartido.bloqueado:
        return CorporativoCompartidoPlan(
          modo: policy.modo,
          accion: AccionNavegacionCorporativoCompartido.mostrarMensajeBloqueo,
          viajeCorporativoId: policy.viajeCorporativoId,
          motivoBloqueo: policy.motivoBloqueo,
          mensajeUsuario: _mensajeBloqueo(policy.motivoBloqueo),
        );
      case ModoCorporativoCompartido.terminalCorp:
        return CorporativoCompartidoPlan(
          modo: policy.modo,
          accion: AccionNavegacionCorporativoCompartido.irMisRutasCorporativas,
          viajeCorporativoId: policy.viajeCorporativoId,
        );
      case ModoCorporativoCompartido.rutaCorporativaEnCurso:
        if (ctx.poolNoCorporativoBloqueante &&
            policy.viajeCorporativoId.isNotEmpty &&
            ctx.viajeActivoId.isNotEmpty &&
            ctx.viajeActivoId != policy.viajeCorporativoId) {
          return CorporativoCompartidoPlan(
            modo: policy.modo,
            accion: AccionNavegacionCorporativoCompartido.encolarRutaCorporativa,
            viajeCorporativoId: policy.viajeCorporativoId,
            mensajeUsuario:
                'Tenés un viaje en curso. La ruta corporativa quedó en cola.',
          );
        }
        return CorporativoCompartidoPlan(
          modo: policy.modo,
          accion: AccionNavegacionCorporativoCompartido.abrirRutaCorporativa,
          viajeCorporativoId: policy.viajeCorporativoId,
        );
      case ModoCorporativoCompartido.esperaAsignacionCorp:
        return const CorporativoCompartidoPlan(
          modo: ModoCorporativoCompartido.esperaAsignacionCorp,
          accion: AccionNavegacionCorporativoCompartido.permanecerEnPool,
          mensajeUsuario:
              'Tu ruta corporativa se publicará antes de la recogida. '
              'Revisá Mis rutas o esperá la notificación.',
        );
      case ModoCorporativoCompartido.homeLibre:
        return const CorporativoCompartidoPlan(
          modo: ModoCorporativoCompartido.homeLibre,
          accion: AccionNavegacionCorporativoCompartido.permanecerEnPool,
        );
    }
  }

  static String _mensajeBloqueo(String motivo) {
    return switch (motivo) {
      'viaje_superseded' => 'Esta ruta fue reemplazada o cancelada.',
      'empresa_no_vigente' => 'Esta empresa ya no opera con RAI.',
      'no_asignado' => 'Esta ruta no está asignada a tu cuenta.',
      'servicio_corporativo_no_habilitado' =>
        'El servicio corporativo no está activo.',
      _ => 'No podés abrir esta ruta corporativa ahora.',
    };
  }
}