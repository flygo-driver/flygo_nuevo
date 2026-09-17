import 'dart:math' as math;

/// Destinos premium (aeropuertos, corredores turísticos) con recargo de mercado.
class ZonaPremiumRd {
  const ZonaPremiumRd({
    required this.id,
    required this.nombre,
    required this.lat,
    required this.lon,
    required this.radioKm,
    required this.factor,
    this.pisoCarroRd,
  });

  final String id;
  final String nombre;
  final double lat;
  final double lon;
  final double radioKm;
  final double factor;
  final double? pisoCarroRd;
}

abstract final class ZonasPremiumRd {
  ZonasPremiumRd._();

  static const List<ZonaPremiumRd> catalogo = <ZonaPremiumRd>[
    ZonaPremiumRd(
      id: 'sdq',
      nombre: 'Aeropuerto Las Américas (SDQ)',
      lat: 18.4297,
      lon: -69.6689,
      radioKm: 5.5,
      factor: 1.22,
      pisoCarroRd: 980,
    ),
    ZonaPremiumRd(
      id: 'jbq',
      nombre: 'Aeropuerto La Isabela (JBQ)',
      lat: 18.5725,
      lon: -69.9856,
      radioKm: 3.5,
      factor: 1.15,
      pisoCarroRd: 450,
    ),
  ];

  static double distanciaKmEntre(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const double r = 6371.0;
    final double dLat = _deg2rad(lat2 - lat1);
    final double dLon = _deg2rad(lon2 - lon1);
    final double a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_deg2rad(lat1)) *
            math.cos(_deg2rad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final double c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return r * c;
  }

  static double _deg2rad(double deg) => deg * (math.pi / 180.0);

  static ZonaPremiumRd? zonaEnPunto({
    required double lat,
    required double lon,
  }) {
    if (!lat.isFinite || !lon.isFinite) return null;
    for (final z in catalogo) {
      final d = distanciaKmEntre(lat, lon, z.lat, z.lon);
      if (d <= z.radioKm) return z;
    }
    return null;
  }

  static ZonaPremiumRd? zonaEnTrayecto({
    double? latOrigen,
    double? lonOrigen,
    double? latDestino,
    double? lonDestino,
    String? subtipoTurismo,
  }) {
    if (subtipoTurismo != null) {
      final s = subtipoTurismo.toUpperCase();
      if (s.contains('AEROPUERTO') || s.contains('SDQ') || s.contains('AILA')) {
        return catalogo.firstWhere((z) => z.id == 'sdq');
      }
      if (s.contains('JBQ') || s.contains('ISABELA')) {
        return catalogo.firstWhere((z) => z.id == 'jbq');
      }
    }
    if (latOrigen != null && lonOrigen != null) {
      final z = zonaEnPunto(lat: latOrigen, lon: lonOrigen);
      if (z != null) return z;
    }
    if (latDestino != null && lonDestino != null) {
      return zonaEnPunto(lat: latDestino, lon: lonDestino);
    }
    return null;
  }
}
