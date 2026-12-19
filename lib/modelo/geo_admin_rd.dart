/// División política RD (31 provincias + Distrito Nacional). Solo lectura / normalización.
library;

class GeoAdminRdProvincia {
  const GeoAdminRdProvincia({
    required this.codigo,
    required this.nombreOficial,
    this.alias = const <String>[],
  });

  final String codigo;
  final String nombreOficial;
  final List<String> alias;
}

/// Cobertura nacional RAI (diagnóstico geo). No sustituye geocodificación oficial INE.
abstract final class GeoAdminRd {
  GeoAdminRd._();

  /// Bounding box continental RD (+margen costero/islas menores cercanas).
  static const double latMin = 17.45;
  static const double latMax = 19.98;
  static const double lonMin = -72.05;
  static const double lonMax = -68.25;

  /// Gran área metro Santo Domingo (provincias administrativas, no precio).
  static const Set<String> codigosMetroSantoDomingo = <String>{
    'distrito_nacional',
    'santo_domingo',
  };

  static const List<GeoAdminRdProvincia> provincias = <GeoAdminRdProvincia>[
    GeoAdminRdProvincia(
      codigo: 'distrito_nacional',
      nombreOficial: 'Distrito Nacional',
      alias: <String>['dn', 'distrito nacional', 'santo domingo dn'],
    ),
    GeoAdminRdProvincia(
      codigo: 'santo_domingo',
      nombreOficial: 'Santo Domingo',
      alias: <String>[
        'provincia santo domingo',
        'santo domingo province',
        'sd provincia',
      ],
    ),
    GeoAdminRdProvincia(codigo: 'azua', nombreOficial: 'Azua'),
    GeoAdminRdProvincia(codigo: 'bahoruco', nombreOficial: 'Bahoruco'),
    GeoAdminRdProvincia(codigo: 'barahona', nombreOficial: 'Barahona'),
    GeoAdminRdProvincia(codigo: 'dajabon', nombreOficial: 'Dajabón'),
    GeoAdminRdProvincia(codigo: 'duarte', nombreOficial: 'Duarte'),
    GeoAdminRdProvincia(codigo: 'el_seibo', nombreOficial: 'El Seibo'),
    GeoAdminRdProvincia(codigo: 'elias_pina', nombreOficial: 'Elías Piña'),
    GeoAdminRdProvincia(codigo: 'espaillat', nombreOficial: 'Espaillat'),
    GeoAdminRdProvincia(codigo: 'hato_mayor', nombreOficial: 'Hato Mayor'),
    GeoAdminRdProvincia(
      codigo: 'hermanas_mirabal',
      nombreOficial: 'Hermanas Mirabal',
      alias: <String>['salcedo provincia', 'hermanas mirabal'],
    ),
    GeoAdminRdProvincia(codigo: 'independencia', nombreOficial: 'Independencia'),
    GeoAdminRdProvincia(codigo: 'la_altagracia', nombreOficial: 'La Altagracia'),
    GeoAdminRdProvincia(codigo: 'la_romana', nombreOficial: 'La Romana'),
    GeoAdminRdProvincia(codigo: 'la_vega', nombreOficial: 'La Vega'),
    GeoAdminRdProvincia(
      codigo: 'maria_trinidad_sanchez',
      nombreOficial: 'María Trinidad Sánchez',
      alias: <String>['maria trinidad sanchez', 'nagua provincia'],
    ),
    GeoAdminRdProvincia(
      codigo: 'monsenor_nouel',
      nombreOficial: 'Monseñor Nouel',
      alias: <String>['bonao provincia', 'monsenor nouel'],
    ),
    GeoAdminRdProvincia(codigo: 'monte_cristi', nombreOficial: 'Monte Cristi'),
    GeoAdminRdProvincia(codigo: 'monte_plata', nombreOficial: 'Monte Plata'),
    GeoAdminRdProvincia(codigo: 'pedernales', nombreOficial: 'Pedernales'),
    GeoAdminRdProvincia(codigo: 'peravia', nombreOficial: 'Peravia'),
    GeoAdminRdProvincia(codigo: 'puerto_plata', nombreOficial: 'Puerto Plata'),
    GeoAdminRdProvincia(codigo: 'samana', nombreOficial: 'Samaná'),
    GeoAdminRdProvincia(codigo: 'san_cristobal', nombreOficial: 'San Cristóbal'),
    GeoAdminRdProvincia(
      codigo: 'san_jose_deocoa',
      nombreOficial: 'San José de Ocoa',
      alias: <String>['san jose de ocoa'],
    ),
    GeoAdminRdProvincia(codigo: 'san_juan', nombreOficial: 'San Juan'),
    GeoAdminRdProvincia(
      codigo: 'san_pedro_de_macoris',
      nombreOficial: 'San Pedro de Macorís',
      alias: <String>['san pedro de macoris'],
    ),
    GeoAdminRdProvincia(
      codigo: 'sanchez_ramirez',
      nombreOficial: 'Sánchez Ramírez',
      alias: <String>['sanchez ramirez', 'cotui provincia'],
    ),
    GeoAdminRdProvincia(
      codigo: 'santiago',
      nombreOficial: 'Santiago',
      alias: <String>[
        'santiago de los caballeros provincia',
        'provincia santiago',
      ],
    ),
    GeoAdminRdProvincia(
      codigo: 'santiago_rodriguez',
      nombreOficial: 'Santiago Rodríguez',
      alias: <String>['santiago rodriguez'],
    ),
    GeoAdminRdProvincia(codigo: 'valverde', nombreOficial: 'Valverde'),
  ];

  static bool coordenadasEnTerritorio({
    required double lat,
    required double lon,
  }) {
    if (!lat.isFinite || !lon.isFinite) return false;
    return lat >= latMin &&
        lat <= latMax &&
        lon >= lonMin &&
        lon <= lonMax;
  }

  static bool esProvinciaMetroSantoDomingo(String? codigoProvincia) {
    if (codigoProvincia == null || codigoProvincia.isEmpty) return false;
    return codigosMetroSantoDomingo.contains(codigoProvincia);
  }
}