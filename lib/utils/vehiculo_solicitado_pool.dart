import 'package:flygo_nuevo/modelo/tarifas_tramos_config.dart';

/// Coherencia pool normal: lo que pidió el cliente vs vehículo registrado del taxista.
abstract final class VehiculoSolicitadoPool {
  static const String codigoRechazoClaim = 'vehiculo-no-compatible';

  static String tipoSolicitadoDesdeViaje(Map<String, dynamic> data) {
    final String desdeCampo = TarifasTramosConfig.normalizarClaveVehiculo(
      (data['tipoVehiculoSolicitado'] ?? '').toString(),
    );
    if (desdeCampo.isNotEmpty &&
        desdeCampo != 'motor' &&
        !_esEtiquetaGenericaPool(desdeCampo)) {
      return desdeCampo;
    }
    final String desdeOriginal = TarifasTramosConfig.normalizarClaveVehiculo(
      (data['tipoVehiculoOriginal'] ?? '').toString(),
    );
    if (desdeOriginal.isEmpty ||
        desdeOriginal == 'motor' ||
        _esEtiquetaGenericaPool(desdeOriginal)) {
      return '';
    }
    return desdeOriginal;
  }

  static String tipoConductorDesdeUsuario(Map<String, dynamic>? uData) {
    if (uData == null) return '';
    return TarifasTramosConfig.normalizarClaveVehiculo(
      (uData['tipoVehiculo'] ?? uData['vehiculoTipo'] ?? '').toString(),
    );
  }

  /// Motor y turismo usan pool/reglas propias (`choferes_turismo`, `subtipoTurismo`).
  /// Taxi/multiparada y espejo Bola (si tiene `tipoVehiculoSolicitado`) sí filtran acá.
  static bool aplicaFiltroVehiculoEnViaje(Map<String, dynamic> data) {
    final String tipoServicio =
        (data['tipoServicio'] ?? 'normal').toString().trim().toLowerCase();
    return tipoServicio != 'motor' && tipoServicio != 'turismo';
  }

  static bool conductorPuedeTomarPorVehiculo({
    required Map<String, dynamic> viajeData,
    String? tipoVehiculoConductor,
  }) {
    if (!aplicaFiltroVehiculoEnViaje(viajeData)) return true;

    final String solicitado = tipoSolicitadoDesdeViaje(viajeData);
    if (solicitado.isEmpty) return true;

    final String conductor = (tipoVehiculoConductor ?? '').trim().isNotEmpty
        ? TarifasTramosConfig.normalizarClaveVehiculo(tipoVehiculoConductor!)
        : '';
    if (conductor.isEmpty) return false;

    return solicitado == conductor;
  }

  static String etiquetaLegible(String claveNorm) {
    switch (claveNorm) {
      case 'Carro':
        return 'Carro';
      case 'Jeepeta':
        return 'Jeepeta';
      case 'Minivan':
        return 'Minivan';
      case 'Minibús':
        return 'Minibús';
      case 'AutobusGuagua':
        return 'Autobús / guagua';
      default:
        return claveNorm;
    }
  }

  static String etiquetaPidenClienteDesdeViaje(Map<String, dynamic> data) {
    final String tipo = tipoSolicitadoDesdeViaje(data);
    if (tipo.isEmpty) return '';
    return 'Piden: ${etiquetaLegible(tipo)}';
  }

  static String mensajeRechazoClaim({
    required Map<String, dynamic> viajeData,
    String? tipoVehiculoConductor,
  }) {
    final String pedido = tipoSolicitadoDesdeViaje(viajeData);
    final String conductor = tipoConductorDesdeUsuario(<String, dynamic>{
      if (tipoVehiculoConductor != null) 'tipoVehiculo': tipoVehiculoConductor,
    });
    if (pedido.isEmpty) {
      return 'Tu vehículo no coincide con lo que pidió este viaje.';
    }
    if (conductor.isEmpty) {
      return 'Este viaje pidió ${etiquetaLegible(pedido)}. '
          'Actualizá el tipo de vehículo en tu perfil.';
    }
    return 'Este viaje pidió ${etiquetaLegible(pedido)}. '
        'Tu perfil es ${etiquetaLegible(conductor)}.';
  }

  static bool _esEtiquetaGenericaPool(String t) {
    final String u = t.toUpperCase();
    return u.contains('NORMAL') ||
        u.contains('🏝') ||
        u.contains('🛵') ||
        u.contains('💚') ||
        u.contains('AHORRA');
  }
}
