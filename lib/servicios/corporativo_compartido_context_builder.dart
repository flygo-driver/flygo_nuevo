import 'package:flutter/foundation.dart';

import 'package:flygo_nuevo/servicios/corporativo_compartido_policy.dart';
import 'package:flygo_nuevo/servicios/corporativo_ruta_service.dart';
import 'package:flygo_nuevo/utils/calculos/estados.dart';

/// Arma [CorporativoCompartidoContext] para la policy (sin Firestore directo).
abstract final class CorporativoCompartidoContextBuilder {
  CorporativoCompartidoContextBuilder._();

  static CorporativoCompartidoViajeSnapshot viajeDesdeDocumento({
    required String viajeId,
    required Map<String, dynamic> data,
    required String uidTaxista,
    required bool listoParaAbrir,
    required bool empresaVigente,
    bool dismissedHoy = false,
    bool enCursoReal = false,
    bool cerradoParaChoferHoy = false,
  }) {
    final id = viajeId.trim();
    final uid = uidTaxista.trim();
    return CorporativoCompartidoViajeSnapshot(
      viajeId: id,
      asignadoAlChofer: _asignadoAlChofer(data, uid),
      completado: data['completado'] == true,
      superseded: _superseded(data),
      empresaVigente: empresaVigente,
      listoParaAbrir: listoParaAbrir,
      modoInformativo: _modoInformativo(data),
      cerradoParaChoferHoy: cerradoParaChoferHoy,
      dismissedHoy: dismissedHoy,
      enCursoReal: enCursoReal,
    );
  }

  static CorporativoCompartidoEsperaSnapshot esperaDesdeOperacion(
    Map<String, dynamic>? operacion,
  ) {
    if (operacion == null || operacion.isEmpty) {
      return const CorporativoCompartidoEsperaSnapshot();
    }
    final rutas = operacion['rutasFijas'] ?? operacion['rutasActivasLista'];
    if (rutas is! List || rutas.isEmpty) {
      return const CorporativoCompartidoEsperaSnapshot();
    }
    var plantillaActiva = false;
    var tieneRutaFijaHoy = false;
    var viajePublicado = false;
    var listoOperacion = false;
    for (final item in rutas) {
      if (item is! Map) continue;
      final m = Map<String, dynamic>.from(item);
      if (m['activa'] == false) continue;
      plantillaActiva = true;
      tieneRutaFijaHoy = true;
      final viajeHoy = (m['viajeHoyId'] ?? '').toString().trim();
      if (viajeHoy.isNotEmpty) viajePublicado = true;
      if (m['listoParaAbrir'] == true) listoOperacion = true;
    }
    return CorporativoCompartidoEsperaSnapshot(
      plantillaActiva: plantillaActiva,
      tieneRutaFijaHoy: tieneRutaFijaHoy,
      viajePublicadoHoy: viajePublicado,
      listoSegunOperacion: listoOperacion,
    );
  }

  static CorporativoCompartidoContext armar({
    required String uidTaxista,
    required CorporativoCompartidoViajeSnapshot viajePreferido,
    Map<String, dynamic>? usuarioData,
    Map<String, dynamic>? operacionData,
    bool poolNoCorporativoBloqueante = false,
    bool servicioCorporativoHabilitado = true,
  }) {
    final u = usuarioData ?? const <String, dynamic>{};
    return CorporativoCompartidoContext(
      uidTaxista: uidTaxista.trim(),
      viajeActivoId: (u['viajeActivoId'] ?? '').toString().trim(),
      siguienteViajeId: (u['siguienteViajeId'] ?? '').toString().trim(),
      viajeCorporativoPreferido: viajePreferido,
      espera: esperaDesdeOperacion(operacionData),
      poolNoCorporativoBloqueante: poolNoCorporativoBloqueante,
      servicioCorporativoHabilitado: servicioCorporativoHabilitado,
    );
  }

  @visibleForTesting
  static bool esCorporativoDoc(Map<String, dynamic> data) {
    final canal = (data['canalAsignacion'] ?? '').toString().trim();
    if (canal == CorporativoRutaService.canalCorporativoFijo) return true;
    if (data['corporativo'] == true) return true;
    if ((data['categoria'] ?? '').toString().trim().toLowerCase() ==
        'corporativo') {
      return true;
    }
    return (data['recaudoDestino'] ?? '').toString().trim() ==
        'empresa_corporativa';
  }

  static bool _modoInformativo(Map<String, dynamic> data) {
    if (data['corporativoModoInformativo'] == false) return false;
    if (data['corporativoModoInformativo'] == true) return true;
    final ex = data['extras'];
    if (ex is Map) {
      if (ex['corporativoModoInformativo'] == false) return false;
      if (ex['corporativoModoInformativo'] == true) return true;
    }
    return esCorporativoDoc(data);
  }

  static bool _superseded(Map<String, dynamic> data) {
    return (data['corporativoSupersedidoPor'] ?? '').toString().trim().isNotEmpty;
  }

  static bool _asignadoAlChofer(Map<String, dynamic> data, String uid) {
    if (uid.isEmpty || !esCorporativoDoc(data)) return false;
    final operativo = (data['uidTaxista'] ?? data['taxistaId'] ?? '')
        .toString()
        .trim();
    if (operativo.isNotEmpty) return operativo == uid;
    return (data['corporativoChoferPreferidoUid'] ?? '').toString().trim() ==
        uid;
  }

  @visibleForTesting
  static bool viajeCerradoParaChoferHoy(Map<String, dynamic> data) {
    if (data['completado'] == true) return true;
    final st = EstadosViaje.normalizar((data['estado'] ?? '').toString());
    return EstadosViaje.esTerminal(st) || EstadosViaje.esCompletado(st);
  }
}