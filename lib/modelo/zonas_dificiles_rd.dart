import 'dart:math' as math;

/// Zonas periféricas / barriales donde el recargo extra aplica solo en mal tiempo.
class ZonaDificilRd {
  const ZonaDificilRd({
    required this.id,
    required this.nombre,
    required this.lat,
    required this.lon,
    required this.radioKm,
  });

  final String id;
  final String nombre;
  final double lat;
  final double lon;
  final double radioKm;
}

/// Catálogo inicial RD (Gran Santo Domingo y periferia). Ampliable por país.
abstract final class ZonasDificilesRd {
  ZonasDificilesRd._();

  static const List<ZonaDificilRd> catalogo = <ZonaDificilRd>[
    ZonaDificilRd(
      id: 'cafe_herrera',
      nombre: 'Café de Herrera',
      lat: 18.468,
      lon: -69.995,
      radioKm: 4.2,
    ),
    ZonaDificilRd(
      id: 'sabana_perdida',
      nombre: 'Sabana Perdida',
      lat: 18.512,
      lon: -69.848,
      radioKm: 5.0,
    ),
    ZonaDificilRd(
      id: 'pantoja',
      nombre: 'Pantoja',
      lat: 18.448,
      lon: -70.072,
      radioKm: 4.5,
    ),
    ZonaDificilRd(
      id: 'los_frailes',
      nombre: 'Los Frailes',
      lat: 18.498,
      lon: -69.875,
      radioKm: 4.0,
    ),
    ZonaDificilRd(
      id: 'san_luis',
      nombre: 'San Luis',
      lat: 18.492,
      lon: -69.928,
      radioKm: 2.8,
    ),
    ZonaDificilRd(
      id: 'hainamosa',
      nombre: 'Hainamosa',
      lat: 18.528,
      lon: -69.782,
      radioKm: 4.2,
    ),
    ZonaDificilRd(
      id: 'almirante_guerra',
      nombre: 'Almirante Guerra',
      lat: 18.558,
      lon: -69.862,
      radioKm: 4.0,
    ),
    ZonaDificilRd(
      id: 'villa_mella',
      nombre: 'Villa Mella',
      lat: 18.545,
      lon: -69.905,
      radioKm: 4.0,
    ),
    ZonaDificilRd(
      id: 'los_alcarrizos',
      nombre: 'Los Alcarrizos',
      lat: 18.505,
      lon: -70.025,
      radioKm: 4.5,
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

  /// Primera zona difícil que contenga el punto (origen o destino).
  static ZonaDificilRd? zonaEnPunto({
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

  /// Viaje toca zona difícil si origen o destino cae dentro de algún radio.
  static ZonaDificilRd? zonaEnTrayecto({
    double? latOrigen,
    double? lonOrigen,
    double? latDestino,
    double? lonDestino,
  }) {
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
