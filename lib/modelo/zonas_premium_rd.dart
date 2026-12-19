import 'dart:math' as math;

import 'tarifas_premium_overrides.dart';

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

  /// Aeropuertos y corredores con pisos de mercado (carro estándar).
  static const List<ZonaPremiumRd> catalogo = <ZonaPremiumRd>[
    ZonaPremiumRd(
      id: 'sdq',
      nombre: 'Aeropuerto Las Américas (SDQ)',
      lat: 18.4297,
      lon: -69.6689,
      radioKm: 7.5,
      factor: 1.24,
      pisoCarroRd: 1055,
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
    ZonaPremiumRd(
      id: 'puj',
      nombre: 'Aeropuerto Punta Cana (PUJ)',
      lat: 18.567367,
      lon: -68.363431,
      radioKm: 6.0,
      factor: 1.18,
      pisoCarroRd: 880,
    ),
    ZonaPremiumRd(
      id: 'sti',
      nombre: 'Aeropuerto Cibao (STI)',
      lat: 19.406093,
      lon: -70.604687,
      radioKm: 5.0,
      factor: 1.14,
      pisoCarroRd: 620,
    ),
    ZonaPremiumRd(
      id: 'pop',
      nombre: 'Aeropuerto Puerto Plata (POP)',
      lat: 19.7579,
      lon: -70.5699,
      radioKm: 4.5,
      factor: 1.12,
      pisoCarroRd: 560,
    ),
    ZonaPremiumRd(
      id: 'lrm',
      nombre: 'Aeropuerto La Romana (LRM)',
      lat: 18.4507,
      lon: -68.9118,
      radioKm: 4.5,
      factor: 1.12,
      pisoCarroRd: 580,
    ),
    ZonaPremiumRd(
      id: 'azs',
      nombre: 'Aeropuerto Samaná El Catey (AZS)',
      lat: 19.2706,
      lon: -69.7379,
      radioKm: 4.0,
      factor: 1.12,
      pisoCarroRd: 520,
    ),
  ];

  static ZonaPremiumRd? porId(String id) {
    for (final z in catalogo) {
      if (z.id == id) return z;
    }
    return null;
  }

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

  static double radioEfectivoKm(ZonaPremiumRd z) {
    if (z.id == 'sdq') return TarifasPremiumOverrides.radioSdqKm;
    return z.radioKm;
  }

  static ZonaPremiumRd? zonaEnPunto({
    required double lat,
    required double lon,
  }) {
    if (!lat.isFinite || !lon.isFinite) return null;
    ZonaPremiumRd? mejor;
    var mejorD = double.infinity;
    for (final z in catalogo) {
      final d = distanciaKmEntre(lat, lon, z.lat, z.lon);
      if (d <= radioEfectivoKm(z) && d < mejorD) {
        mejor = z;
        mejorD = d;
      }
    }
    return mejor;
  }

  /// Resuelve aeropuerto por texto turismo (sin mapear "AEROPUERTO" genérico a SDQ).
  static ZonaPremiumRd? zonaDesdeSubtipoTurismo(String? subtipoTurismo) {
    if (subtipoTurismo == null || subtipoTurismo.trim().isEmpty) return null;
    final s = subtipoTurismo.toUpperCase();
    if (s.contains('PUJ') || s.contains('PUNTA CANA')) return porId('puj');
    if (s.contains('STI') || s.contains('CIBAO')) return porId('sti');
    if (s.contains('POP') || s.contains('PUERTO PLATA')) return porId('pop');
    if (s.contains('LRM') || s.contains('LA ROMANA')) return porId('lrm');
    if (s.contains('AZS') || s.contains('EL CATEY') || s.contains('SAMANA')) {
      return porId('azs');
    }
    if (s.contains('JBQ') || s.contains('ISABELA')) return porId('jbq');
    if (s.contains('SDQ') ||
        s.contains('AILA') ||
        s.contains('LAS AMERICAS') ||
        s.contains('LAS AMÉRICAS')) {
      return porId('sdq');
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
    final porTexto = zonaDesdeSubtipoTurismo(subtipoTurismo);
    if (porTexto != null) return porTexto;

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