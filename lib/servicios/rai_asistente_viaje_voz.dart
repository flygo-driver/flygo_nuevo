import 'package:flygo_nuevo/servicios/lugares_service.dart';
import 'package:flygo_nuevo/servicios/rai_offline_cotizacion_service.dart';
import 'package:flygo_nuevo/servicios/tarifa_service_unificado.dart';
import 'package:flygo_nuevo/utils/flags.dart';
import 'package:flygo_nuevo/utils/rai_destino_desde_voz.dart';
import 'package:geolocator/geolocator.dart';

/// Cotización breve mostrada en el asistente antes de abrir Programar viaje.
class RaiAsistenteCotizacionVoz {
  const RaiAsistenteCotizacionVoz({
    required this.precioRd,
    required this.distanciaKm,
    required this.tipoServicio,
    required this.tipoVehiculo,
    this.estimadoOffline = false,
  });

  final double precioRd;
  final double distanciaKm;
  final String tipoServicio;
  final String tipoVehiculo;
  final bool estimadoOffline;
}

/// Servicio / vehículo + tarifa al pedir viaje por voz (alineado con Programar viaje).
abstract final class RaiAsistenteViajeVoz {
  static const List<String> tiposVehiculoTaxi = <String>[
    'Carro',
    'Jeepeta',
    'Minibús',
    'Minivan',
    'AutobusGuagua',
  ];

  static String tipoServicioDesdeAnalisis(RaiDestinoDesdeVozAnalisis analisis) {
    if (analisis.preferMotor) return 'motor';
    if (analisis.preferTurismo) return 'turismo';
    return 'normal';
  }

  /// Mismas etiquetas que el dropdown de taxi en [ProgramarViaje].
  static String tipoVehiculoDesdeTexto(String raw) {
    final q = raw.toLowerCase();
    if (_match(q, ['motor', 'moto', 'motocicleta'])) return 'Carro';

    if (_match(q, [
      'jeepeta',
      'jeep',
      '4x4',
      'camioneta',
      'suv',
      'terreno',
    ])) {
      return 'Jeepeta';
    }
    if (_match(q, ['minibús', 'minibus', 'minibuses'])) {
      return 'Minibús';
    }
    if (_match(q, [
      'minivan',
      'van',
      'furgoneta',
      'grupo grande',
      'somos muchos',
      '7 personas',
      '8 personas',
      'familia grande',
    ])) {
      return 'Minivan';
    }
    if (_match(q, [
      'guagua',
      'autobus',
      'autobús',
      'bus grande',
      'colectivo grande',
    ])) {
      return 'AutobusGuagua';
    }
    if (_match(q, ['carro', 'sedan', 'taxi'])) return 'Carro';

    final double? dist = _distanciaInterurbinalHeuristicaKm(q);
    if (dist != null && dist > 45) return 'Jeepeta';

    return 'Carro';
  }

  static String tipoVehiculoParaUi({
    required String tipoServicio,
    required String textoUsuario,
  }) {
    if (tipoServicio == 'motor') return 'Carro';
    return tipoVehiculoDesdeTexto(textoUsuario);
  }

  static Future<RaiAsistenteCotizacionVoz?> cotizarAhora({
    required DetalleLugar destino,
    required String tipoServicio,
    required String tipoVehiculo,
  }) async {
    try {
      Position? pos = await Geolocator.getLastKnownPosition();
      pos ??= await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      final TarifaServiceUnificado servicio = TarifaServiceUnificado();
      await servicio.recargarConfiguracionTarifas();

      final RaiDistanciaCotizacion? distRes =
          await RaiOfflineCotizacionService.resolverDistancia(
        originLat: pos.latitude,
        originLon: pos.longitude,
        destLat: destino.lat,
        destLon: destino.lon,
        useDirections: kUseDirectionsForDistance,
        maxKmCotizable: servicio.distanciaMaximaCotizableKm,
      );
      if (distRes == null || distRes.km <= 0) return null;

      const int contadorViajes = 1;

      final String vehiculoCot = tipoServicio == 'motor' ? 'Carro' : tipoVehiculo;

      final ({double precio, Map<String, dynamic>? desglose}) res;
      if (tipoServicio == 'motor') {
        res = await servicio.calcularPrecioConDesglose(
          tipoServicio: 'motor',
          distanciaKm: distRes.km,
          contadorViajes: contadorViajes,
          directionsCotizacion: distRes.directions,
          latOrigenCotizacion: pos.latitude,
          lonOrigenCotizacion: pos.longitude,
          latDestinoCotizacion: destino.lat,
          lonDestinoCotizacion: destino.lon,
        );
      } else if (tipoServicio == 'turismo') {
        res = await servicio.calcularPrecioConDesglose(
          tipoServicio: 'turismo',
          tipoVehiculo: _turismoClaveDesdeEtiquetaTaxi(vehiculoCot),
          subtipoTurismo: 'interurbano',
          distanciaKm: distRes.km,
          contadorViajes: contadorViajes,
          directionsCotizacion: distRes.directions,
          latOrigenCotizacion: pos.latitude,
          lonOrigenCotizacion: pos.longitude,
          latDestinoCotizacion: destino.lat,
          lonDestinoCotizacion: destino.lon,
        );
      } else {
        res = await servicio.calcularPrecioConDesglose(
          tipoServicio: 'normal',
          tipoVehiculo: vehiculoCot,
          distanciaKm: distRes.km,
          contadorViajes: contadorViajes,
          directionsCotizacion: distRes.directions,
          latOrigenCotizacion: pos.latitude,
          lonOrigenCotizacion: pos.longitude,
          latDestinoCotizacion: destino.lat,
          lonDestinoCotizacion: destino.lon,
        );
      }

      if (res.precio <= 0) return null;

      return RaiAsistenteCotizacionVoz(
        precioRd: res.precio,
        distanciaKm: distRes.km,
        tipoServicio: tipoServicio,
        tipoVehiculo: vehiculoCot,
        estimadoOffline: distRes.estimadoOffline,
      );
    } catch (_) {
      return null;
    }
  }

  static String _turismoClaveDesdeEtiquetaTaxi(String etiqueta) {
    switch (etiqueta) {
      case 'Jeepeta':
        return 'jeepeta';
      case 'Minivan':
      case 'Minibús':
        return 'minivan';
      case 'AutobusGuagua':
        return 'bus';
      default:
        return 'carro';
    }
  }

  static double? _distanciaInterurbinalHeuristicaKm(String q) {
    if (q.contains('yamasa')) return 55;
    if (q.contains('bani') || q.contains('baní')) return 65;
    if (q.contains('santiago') && !q.contains('santo domingo')) return 155;
    if (q.contains('punta cana') || q.contains('bavaro') || q.contains('bávaro')) {
      return 180;
    }
    return null;
  }

  static bool _match(String q, List<String> keys) {
    for (final k in keys) {
      if (q.contains(k)) return true;
    }
    return false;
  }
}