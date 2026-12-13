import 'package:flutter/foundation.dart';

/// Modo único chofer — corporativo compartido (ruta fija multiparada).
enum ModoCorporativoCompartido {
  homeLibre,
  rutaCorporativaEnCurso,
  esperaAsignacionCorp,
  terminalCorp,
  bloqueado,
}

/// Snapshot del viaje corporativo candidato (sin Firestore en la policy).
@immutable
class CorporativoCompartidoViajeSnapshot {
  const CorporativoCompartidoViajeSnapshot({
    required this.viajeId,
    this.asignadoAlChofer = false,
    this.completado = false,
    this.superseded = false,
    this.empresaVigente = true,
    this.listoParaAbrir = false,
    this.modoInformativo = true,
    this.cerradoParaChoferHoy = false,
    this.dismissedHoy = false,
    this.enCursoReal = false,
  });

  final String viajeId;
  final bool asignadoAlChofer;
  final bool completado;
  final bool superseded;
  final bool empresaVigente;
  final bool listoParaAbrir;
  final bool modoInformativo;
  final bool cerradoParaChoferHoy;
  final bool dismissedHoy;
  /// `corporativoModoInformativo: false` y estado operativo pool.
  final bool enCursoReal;

  bool get operable =>
      viajeId.isNotEmpty &&
      asignadoAlChofer &&
      empresaVigente &&
      !superseded &&
      !completado &&
      !cerradoParaChoferHoy;
}

/// Plantilla / ruta fija esperando publicación o ventana de apertura.
@immutable
class CorporativoCompartidoEsperaSnapshot {
  const CorporativoCompartidoEsperaSnapshot({
    this.tieneRutaFijaHoy = false,
    this.viajePublicadoHoy = false,
    this.listoSegunOperacion = false,
    this.plantillaActiva = false,
    this.viajeListoParaUi = false,
  });

  final bool tieneRutaFijaHoy;
  final bool viajePublicadoHoy;
  final bool listoSegunOperacion;
  final bool plantillaActiva;

  /// Viaje publicado pero ventana aún cerrada (`corporativoListoParaAbrirEnCurso`).
  final bool viajeListoParaUi;
}

@immutable
class CorporativoCompartidoContext {
  const CorporativoCompartidoContext({
    this.uidTaxista = '',
    this.viajeActivoId = '',
    this.siguienteViajeId = '',
    this.viajeCorporativoPreferido,
    this.espera,
    this.poolNoCorporativoBloqueante = false,
    this.servicioCorporativoHabilitado = true,
  });

  final String uidTaxista;
  final String viajeActivoId;
  final String siguienteViajeId;
  final CorporativoCompartidoViajeSnapshot? viajeCorporativoPreferido;
  final CorporativoCompartidoEsperaSnapshot? espera;
  final bool poolNoCorporativoBloqueante;
  final bool servicioCorporativoHabilitado;
}

class CorporativoCompartidoPolicyResult {
  const CorporativoCompartidoPolicyResult({
    required this.modo,
    this.viajeCorporativoId = '',
    this.motivoBloqueo = '',
  });

  final ModoCorporativoCompartido modo;
  final String viajeCorporativoId;
  final String motivoBloqueo;
}

/// Cerebro puro: el [CorporativoCompartidoCoordinator] arma el contexto desde servicios.
abstract final class CorporativoCompartidoPolicy {
  CorporativoCompartidoPolicy._();

  static CorporativoCompartidoPolicyResult resolver(
    CorporativoCompartidoContext ctx,
  ) {
    if (!ctx.servicioCorporativoHabilitado) {
      return const CorporativoCompartidoPolicyResult(
        modo: ModoCorporativoCompartido.bloqueado,
        motivoBloqueo: 'servicio_corporativo_no_habilitado',
      );
    }

    final CorporativoCompartidoViajeSnapshot? v = ctx.viajeCorporativoPreferido;

    if (v != null && v.viajeId.isNotEmpty) {
      if (v.superseded) {
        return CorporativoCompartidoPolicyResult(
          modo: ModoCorporativoCompartido.bloqueado,
          viajeCorporativoId: v.viajeId,
          motivoBloqueo: 'viaje_superseded',
        );
      }
      if (!v.empresaVigente) {
        return CorporativoCompartidoPolicyResult(
          modo: ModoCorporativoCompartido.bloqueado,
          viajeCorporativoId: v.viajeId,
          motivoBloqueo: 'empresa_no_vigente',
        );
      }
      if (!v.asignadoAlChofer) {
        return CorporativoCompartidoPolicyResult(
          modo: ModoCorporativoCompartido.bloqueado,
          viajeCorporativoId: v.viajeId,
          motivoBloqueo: 'no_asignado',
        );
      }
      if (v.completado || v.cerradoParaChoferHoy) {
        return CorporativoCompartidoPolicyResult(
          modo: ModoCorporativoCompartido.terminalCorp,
          viajeCorporativoId: v.viajeId,
        );
      }
    }

    final String activoCorpId = _idCorpActivo(ctx);
    if (activoCorpId.isNotEmpty && v != null && v.operable) {
      if (v.enCursoReal ||
          v.listoParaAbrir ||
          activoCorpId == v.viajeId ||
          ctx.viajeActivoId == v.viajeId) {
        return CorporativoCompartidoPolicyResult(
          modo: ModoCorporativoCompartido.rutaCorporativaEnCurso,
          viajeCorporativoId: v.viajeId,
        );
      }
    }

    if (v != null && v.operable && v.listoParaAbrir && !v.dismissedHoy) {
      return CorporativoCompartidoPolicyResult(
        modo: ModoCorporativoCompartido.rutaCorporativaEnCurso,
        viajeCorporativoId: v.viajeId,
      );
    }

    final CorporativoCompartidoEsperaSnapshot? esp = ctx.espera;
    if (esp != null && esp.plantillaActiva && esp.tieneRutaFijaHoy) {
      final bool publicado = esp.viajePublicadoHoy;
      final bool listo = esp.listoSegunOperacion || esp.viajeListoParaUi;
      if (!publicado || (publicado && !listo)) {
        return const CorporativoCompartidoPolicyResult(
          modo: ModoCorporativoCompartido.esperaAsignacionCorp,
        );
      }
    }

    if (v != null && v.operable && !v.listoParaAbrir && !v.dismissedHoy) {
      return CorporativoCompartidoPolicyResult(
        modo: ModoCorporativoCompartido.esperaAsignacionCorp,
        viajeCorporativoId: v.viajeId,
      );
    }

    if (v != null &&
        v.operable &&
        v.dismissedHoy &&
        !v.completado &&
        !v.cerradoParaChoferHoy) {
      return CorporativoCompartidoPolicyResult(
        modo: ModoCorporativoCompartido.homeLibre,
        viajeCorporativoId: v.viajeId,
      );
    }

    return const CorporativoCompartidoPolicyResult(
      modo: ModoCorporativoCompartido.homeLibre,
    );
  }

  static String _idCorpActivo(CorporativoCompartidoContext ctx) {
    final String activo = ctx.viajeActivoId.trim();
    if (activo.isNotEmpty) return activo;
    return (ctx.siguienteViajeId).trim();
  }
}