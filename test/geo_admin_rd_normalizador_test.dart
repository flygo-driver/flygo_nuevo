import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/modelo/geo_admin_rd.dart';
import 'package:flygo_nuevo/modelo/tarifa_trayecto_geo.dart';
import 'package:flygo_nuevo/servicios/geo_admin_rd_normalizador.dart';
import 'package:flygo_nuevo/servicios/tarifa_trayecto_geo_orquestador.dart';

void main() {
  test('32 divisiones de primer nivel', () {
    expect(GeoAdminRd.provincias.length, 32);
  });

  test('normaliza alias provincia Santiago', () {
    expect(
      GeoAdminRdNormalizador.canonicalCodigoProvincia('Santiago'),
      'santiago',
    );
    expect(
      GeoAdminRdNormalizador.canonicalCodigoProvincia('Provincia Santo Domingo'),
      'santo_domingo',
    );
  });

  test('coords dentro de RD vs fuera', () {
    expect(
      GeoAdminRd.coordenadasEnTerritorio(lat: 18.48, lon: -69.9),
      isTrue,
    );
    expect(
      GeoAdminRd.coordenadasEnTerritorio(lat: 40.7, lon: -74.0),
      isFalse,
    );
  });

  test('metro DN a Santo Domingo Este sin pisar precio', () {
    final r = TarifaTrayectoGeoOrquestador.clasificarParaCotizacion(
      distanciaRutaKm: 22,
      latOrigen: 18.486,
      lonOrigen: -69.905,
      latDestino: 18.457,
      lonDestino: -69.614,
      origenEstructurado: const TarifaTrayectoGeoUbicacion(
        provincia: 'Distrito Nacional',
        municipio: 'Distrito Nacional',
        fuente: TarifaTrayectoGeoFuente.estructurada,
      ),
      destinoEstructurado: const TarifaTrayectoGeoUbicacion(
        provincia: 'Santo Domingo',
        municipio: 'Santo Domingo Este',
        fuente: TarifaTrayectoGeoFuente.estructurada,
      ),
    );
    expect(r.tipoTrayecto, TarifaTrayectoTipo.interProvincial);
    expect(r.granAreaMetropolitana, 'metro_santo_domingo');
    expect(r.dentroRepublicaDominicana, isTrue);
  });
}