import '../modelo/tarifa_trayecto_geo.dart';

/// Parseo puro de respuestas geográficas (sin HTTP). Alineado a convenciones Google RD.
abstract final class TarifaTrayectoGeoParser {
  TarifaTrayectoGeoParser._();

  static TarifaTrayectoGeoUbicacion desdeAddressComponents({
    required List<Map<String, dynamic>> components,
    double? lat,
    double? lon,
  }) {
    String? pick(List<String> types) {
      for (final c in components) {
        final rawTypes = c['types'];
        if (rawTypes is! List) continue;
        final set = rawTypes.map((e) => e.toString()).toSet();
        for (final t in types) {
          if (set.contains(t)) {
            final name = (c['long_name'] ?? c['short_name'] ?? '').toString();
            if (name.trim().isNotEmpty) return name.trim();
          }
        }
      }
      return null;
    }

    final provincia = pick(<String>[
      'administrative_area_level_1',
    ]);
    final municipio = pick(<String>[
      'locality',
      'administrative_area_level_2',
    ]);
    final sector = pick(<String>[
      'sublocality',
      'sublocality_level_1',
      'neighborhood',
      'administrative_area_level_3',
    ]);
    final localidad = pick(<String>['locality', 'postal_town']);

    return TarifaTrayectoGeoUbicacion(
      provincia: provincia,
      municipio: municipio,
      sector: sector,
      localidad: localidad,
      lat: lat,
      lon: lon,
      fuente: TarifaTrayectoGeoFuente.googleAddressComponents,
    );
  }

  /// Equivalente a [geocoding] Placemark / `_formatearPlacemarkRD` en lugares_service.
  static TarifaTrayectoGeoUbicacion desdePlacemarkRd({
    String? administrativeArea,
    String? locality,
    String? subAdministrativeArea,
    String? subLocality,
    double? lat,
    double? lon,
  }) {
    final municipio = _primerNoVacio(locality, subAdministrativeArea);
    return TarifaTrayectoGeoUbicacion(
      provincia: administrativeArea?.trim(),
      municipio: municipio,
      sector: subLocality?.trim(),
      localidad: municipio,
      lat: lat,
      lon: lon,
      fuente: TarifaTrayectoGeoFuente.estructurada,
    );
  }

  static String? _primerNoVacio(String? a, String? b) {
    final x = a?.trim();
    if (x != null && x.isNotEmpty) return x;
    final y = b?.trim();
    if (y != null && y.isNotEmpty) return y;
    return null;
  }
}