import 'package:flygo_nuevo/utils/calculos/estados.dart';

/// Pantalla / flujo único para Bola Ahorro (paridad [ClienteModoViajePolicy]).
enum BolaModoOperativo {
  tableroNegociacion,
  viajeEnCursoRai,
  terminalBola,
  bloqueado,
}

/// Decide navegación Bola sin inferir por listeners sueltos.
abstract final class BolaModoOperativoPolicy {
  BolaModoOperativoPolicy._();

  /// Espejo listo para [ViajeEnCursoCliente] / [ViajeEnCursoTaxista].
  static bool espejoListo(Map<String, dynamic>? viajeDoc) {
    if (viajeDoc == null || viajeDoc.isEmpty) return false;

    final String uidTx = (viajeDoc['uidTaxista'] ?? viajeDoc['taxistaId'] ?? '')
        .toString()
        .trim();
    if (uidTx.isEmpty) return false;

    if (viajeDoc['aceptado'] == true) return true;

    final String st =
        EstadosViaje.normalizar((viajeDoc['estado'] ?? '').toString());
    if (EstadosViaje.activos.contains(st)) return true;

    if (viajeDoc['activo'] == true &&
        viajeDoc['bolaNegociacionAbierta'] != true) {
      return true;
    }

    // Negociación abierta sin acuerdo operativo aún.
    if (viajeDoc['bolaNegociacionAbierta'] == true) return false;

    if (viajeDoc['activo'] == true) return true;

    return false;
  }

  static BolaModoOperativo resolver({
    Map<String, dynamic>? bolaDoc,
    Map<String, dynamic>? viajeDoc,
  }) {
    if (bolaDoc == null || bolaDoc.isEmpty) {
      return BolaModoOperativo.bloqueado;
    }

    final String estadoBola =
        (bolaDoc['estado'] ?? '').toString().trim().toLowerCase();
    final bool bolaYaAcordadaOEnCurso =
        estadoBola == 'acordada' || estadoBola == 'en_curso';

    if (estadoBola == 'finalizada' || estadoBola == 'cancelada') {
      return BolaModoOperativo.terminalBola;
    }

    // Negociación abierta en espejo. Tras acuerdo, caché local puede tardar en
    // reflejar `bolaNegociacionAbierta: false` → no volver al tablero.
    if (viajeDoc != null &&
        viajeDoc.isNotEmpty &&
        viajeDoc['bolaNegociacionAbierta'] == true) {
      if (bolaYaAcordadaOEnCurso) {
        if (espejoListo(viajeDoc)) {
          return BolaModoOperativo.viajeEnCursoRai;
        }
        return BolaModoOperativo.bloqueado;
      }
      return BolaModoOperativo.tableroNegociacion;
    }

    if (estadoBola == 'abierta') {
      return BolaModoOperativo.tableroNegociacion;
    }

    if (estadoBola == 'acordada' || estadoBola == 'en_curso') {
      if (espejoListo(viajeDoc)) {
        return BolaModoOperativo.viajeEnCursoRai;
      }
      return BolaModoOperativo.bloqueado;
    }

    return BolaModoOperativo.tableroNegociacion;
  }
}