import 'package:flygo_nuevo/modelo/viaje.dart';
import 'package:flygo_nuevo/servicios/navegacion_externa_launcher.dart';
import 'package:flygo_nuevo/utils/multiparada_ruta_helper.dart';

/// Punto único para resolver origen, destino y legs multiparada antes de Waze/Maps.
abstract final class ViajeNavegacionResolver {
  ViajeNavegacionResolver._();

  static Map<String, dynamic> documento(Viaje v) =>
      MultiparadaRutaHelper.viajeDocDesdeModelo(
        waypoints: v.waypoints,
        extras: v.extras,
        latDestino: v.latDestino,
        lonDestino: v.lonDestino,
        destino: v.destino,
        latCliente: v.latCliente,
        lonCliente: v.lonCliente,
        categoria: (v.extras?['categoria'] ?? '').toString(),
        multiparadaLegsTotal: v.multiparadaLegsTotal,
      );

  static Iterable<({double lat, double lon})> coordsRutaCompletaParaMapa(
    Viaje v,
  ) sync* {
    final ({double lat, double lon, String label})? o = origen(v);
    if (o != null && coordsValidas(o.lat, o.lon)) {
      yield (lat: o.lat, lon: o.lon);
    }
    for (final ({double lat, double lon, String label, bool esFinal}) leg
        in legs(v)) {
      if (coordsValidas(leg.lat, leg.lon)) {
        yield (lat: leg.lat, lon: leg.lon);
      }
    }
  }

  static int totalLegsUi(Viaje v) => MultiparadaRutaHelper.totalLegsUiPreferido(
        legsResueltosLocal: legs(v).length,
        multiparadaLegsTotalServidor: v.multiparadaLegsTotal,
      );

  static List<({double lat, double lon, String label, bool esFinal})> legs(
    Viaje v,
  ) =>
      MultiparadaRutaHelper.legsNavegacionMultiparada(
        viajeData: documento(v),
        waypointsModel: v.waypoints,
        latDestinoModelo: v.latDestino,
        lonDestinoModelo: v.lonDestino,
        labelDestino: v.destino,
      );

  static List<({double lat, double lon, String label, bool esFinal})>
      legsDesdeMap(Map<String, dynamic> data) =>
          MultiparadaRutaHelper.legsNavegacionMultiparada(
            viajeData: data,
            waypointsModel: MultiparadaRutaHelper.waypointsDesdeDoc(data),
            latDestinoModelo: _asDouble(data['latDestino']),
            lonDestinoModelo: _asDouble(data['lonDestino']),
            labelDestino: (data['destino'] ?? '').toString(),
          );

  static ({double lat, double lon, String label})? origen(Viaje v) =>
      MultiparadaRutaHelper.origenParaNavegacion(
        viajeData: documento(v),
        latClienteModelo: v.latCliente,
        lonClienteModelo: v.lonCliente,
        labelOrigen: v.origen,
      );

  static ({double lat, double lon, String label})? destino(Viaje v) {
    final dest = MultiparadaRutaHelper.destinoFinalLegParaNavegacion(
      viajeData: documento(v),
      latDestinoModelo: v.latDestino,
      lonDestinoModelo: v.lonDestino,
      labelDestino: v.destino,
    );
    if (dest == null) return null;
    return (lat: dest.lat, lon: dest.lon, label: dest.label);
  }

  static ({double lat, double lon, String label, bool esFinal})? legEnIndice(
    Viaje v,
    int indice,
  ) {
    final List<({double lat, double lon, String label, bool esFinal})> all =
        legs(v);
    if (indice < 0 || indice >= all.length) return null;
    final leg = all[indice];
    if (!coordsValidas(leg.lat, leg.lon)) return null;
    return leg;
  }

  static bool coordsValidas(double lat, double lon) =>
      NavegacionExternaLauncher.coordsValidas(lat, lon);

  /// Origen para abrir Google Maps «ruta restante»: GPS chofer → última parada
  /// confirmada → recogida del viaje.
  static ({double lat, double lon})? origenParaRutaRestante({
    required Viaje v,
    required Set<int> legsVisitados,
    double? taxistaLat,
    double? taxistaLon,
  }) {
    if (coordsValidas(taxistaLat ?? double.nan, taxistaLon ?? double.nan)) {
      return (lat: taxistaLat!, lon: taxistaLon!);
    }
    final List<({double lat, double lon, String label, bool esFinal})> rutaLegs =
        ViajeNavegacionResolver.legs(v);
    int? ultimoVisitado;
    for (final int i in legsVisitados) {
      if (i < 0 || i >= rutaLegs.length) continue;
      if (ultimoVisitado == null || i > ultimoVisitado) ultimoVisitado = i;
    }
    if (ultimoVisitado != null) {
      final leg = rutaLegs[ultimoVisitado];
      if (coordsValidas(leg.lat, leg.lon)) {
        return (lat: leg.lat, lon: leg.lon);
      }
    }
    final ({double lat, double lon, String label})? pickup = origen(v);
    if (pickup != null && coordsValidas(pickup.lat, pickup.lon)) {
      return (lat: pickup.lat, lon: pickup.lon);
    }
    if (coordsValidas(v.latCliente, v.lonCliente)) {
      return (lat: v.latCliente, lon: v.lonCliente);
    }
    return null;
  }

  static Future<bool> abrirWaze(double lat, double lon) =>
      NavegacionExternaLauncher.abrirWazeDestino(lat, lon);

  static Future<bool> abrirWazeLeg(Viaje v, int indice) async {
    final leg = legEnIndice(v, indice);
    if (leg == null) return false;
    return abrirWaze(leg.lat, leg.lon);
  }

  static Future<bool> abrirWazeDestinoViaje(Viaje v) async {
    final d = destino(v);
    if (d == null) return false;
    return abrirWaze(d.lat, d.lon);
  }

  static Future<bool> abrirWazeOrigen(Viaje v) async {
    final o = origen(v);
    if (o == null) return false;
    return abrirWaze(o.lat, o.lon);
  }

  static double _asDouble(dynamic v) {
    if (v is num && v.isFinite) return v.toDouble();
    final double? d = double.tryParse('$v');
    return d != null && d.isFinite ? d : 0;
  }
}
