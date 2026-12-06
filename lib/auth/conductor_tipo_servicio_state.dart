import 'package:flygo_nuevo/servicios/organizador_giras_perfil_data.dart';

/// Elección en onboarding conductor (4 tarjetas). Taxi incluye pool normal + Bola.
enum ConductorTipoEleccion {
  taxi,
  motor,
  turismo,
  giraOrganizador,
}

/// Estado Firestore del paso "elegir tipo de servicio" (antes del registro operativo).
abstract final class ConductorTipoServicioState {
  ConductorTipoServicioState._();

  static const String flagPendiente = 'conductorTipoServicioPendiente';

  static bool necesitaElegirTipoServicio(Map<String, dynamic> data) {
    final rol = (data['rol'] ?? '').toString().trim().toLowerCase();
    if (rol != 'taxista' && rol != 'driver') return false;

    if (data[flagPendiente] == true) return true;
    if (data[flagPendiente] == false) return false;

    if (OrganizadorGirasPerfilData.esOrganizadorGiras(data)) {
      return false;
    }

    final tipo = _tipoRaw(data);
    if (tipo.isEmpty) return true;
    if (_tiposOperativosConfirmados.contains(tipo)) return false;

    return true;
  }

  static const Set<String> _tiposOperativosConfirmados = {
    'normal',
    'motor',
    'turismo',
    'giras',
    'bola_ahorro', // legacy; equivalente a taxi en pool
  };

  static String _tipoRaw(Map<String, dynamic> data) {
    var t = (data['tipoServicio'] ?? '').toString().trim().toLowerCase();
    if (t.isEmpty) {
      final v = data['vehiculo'];
      if (v is Map) {
        t = (v['tipoServicio'] ?? '').toString().trim().toLowerCase();
      }
    }
    return t;
  }

  /// `tipoServicio` efectivo para pool (taxi = normal).
  static String tipoServicioFirestore(ConductorTipoEleccion eleccion) {
    switch (eleccion) {
      case ConductorTipoEleccion.taxi:
        return 'normal';
      case ConductorTipoEleccion.motor:
        return 'motor';
      case ConductorTipoEleccion.turismo:
        return 'turismo';
      case ConductorTipoEleccion.giraOrganizador:
        return 'giras';
    }
  }

  static String etiquetaTipoConfirmado(Map<String, dynamic> data) {
    final tipo = _tipoRaw(data);
    if (OrganizadorGirasPerfilData.esOrganizadorGiras(data) ||
        tipo == 'giras') {
      return 'Gira / organizador';
    }
    switch (tipo) {
      case 'motor':
        return 'Motor';
      case 'turismo':
        return 'Turismo';
      case 'normal':
      case 'bola_ahorro':
        return 'Taxi / viajes compartidos';
      default:
        return 'Conductor';
    }
  }

  static Map<String, dynamic> patchTrasEleccion(ConductorTipoEleccion eleccion) {
    if (eleccion == ConductorTipoEleccion.giraOrganizador) {
      return {
        flagPendiente: false,
        'tipoServicio': 'giras',
        'perfilOperador': OrganizadorGirasPerfilData.perfilOrganizador,
        'soloGiras': true,
        'registroOrganizadorGirasCompleto': false,
        'registroTaxistaCompleto': false,
        'docsEstado': 'no_aplica',
        'estadoDocumentos': 'no_aplica',
        'documentosCompletos': false,
        'puedeRecibirViajes': false,
        'disponible': false,
      };
    }

    final tipo = tipoServicioFirestore(eleccion);
    return {
      flagPendiente: false,
      'tipoServicio': tipo,
      'registroTaxistaCompleto': false,
      'docsEstado': 'pendiente',
      'estadoDocumentos': 'pendiente',
      'documentosCompletos': false,
      'puedeRecibirViajes': false,
      'disponible': false,
    };
  }

  static Map<String, dynamic> patchReabrirEleccion() {
    return {
      flagPendiente: true,
    };
  }
}