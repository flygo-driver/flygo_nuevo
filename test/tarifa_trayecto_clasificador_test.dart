import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/modelo/tarifa_trayecto_geo.dart';
import 'package:flygo_nuevo/servicios/geo_admin_rd_normalizador.dart';
import 'package:flygo_nuevo/servicios/tarifa_trayecto_clasificador.dart';
import 'package:flygo_nuevo/servicios/tarifa_trayecto_geo_parser.dart';

void main() {
  const umbral = 50.0;

  TarifaTrayectoGeoUbicacion u({
    required double lat,
    required double lon,
    String? provincia,
    String? municipio,
    String? sector,
  }) {
    return TarifaTrayectoGeoUbicacion(
      lat: lat,
      lon: lon,
      provincia: provincia,
      municipio: municipio,
      sector: sector,
      fuente: TarifaTrayectoGeoFuente.estructurada,
    );
  }

  group('umbral interurbano', () {
    test('default nacional 50 km', () {
      expect(
        TarifaTrayectoClasificador.umbralInterurbanoKmDefault(),
        50.0,
      );
    });
  });

  group('clasificacion geografica', () {
    test('1 mismo sector', () {
      final o = u(
        lat: 18.468,
        lon: -69.931,
        provincia: 'Distrito Nacional',
        municipio: 'Distrito Nacional',
        sector: 'Piantini',
      );
      final d = u(
        lat: 18.469,
        lon: -69.932,
        provincia: 'Distrito Nacional',
        municipio: 'Distrito Nacional',
        sector: 'Piantini',
      );
      final r = TarifaTrayectoClasificador.clasificar(
        origen: o,
        destino: d,
        distanciaRutaKm: 1.2,
        umbralInterurbanoKm: umbral,
      );
      expect(r.tipoTrayecto, TarifaTrayectoTipo.intraSector);
      expect(r.interurbanoLargo, isFalse);
      expect(r.confianza, TarifaTrayectoConfianza.alta);
    });

    test('2 sectores distintos mismo municipio', () {
      final o = u(
        lat: 18.468,
        lon: -69.931,
        provincia: 'Distrito Nacional',
        municipio: 'Distrito Nacional',
        sector: 'Piantini',
      );
      final d = u(
        lat: 18.471,
        lon: -69.918,
        provincia: 'Distrito Nacional',
        municipio: 'Distrito Nacional',
        sector: 'Naco',
      );
      final r = TarifaTrayectoClasificador.clasificar(
        origen: o,
        destino: d,
        distanciaRutaKm: 3.5,
        umbralInterurbanoKm: umbral,
      );
      expect(r.tipoTrayecto, TarifaTrayectoTipo.intraCiudad);
      expect(r.interurbanoLargo, isFalse);
    });

    test('3 municipios distintos misma provincia', () {
      final o = u(
        lat: 19.451,
        lon: -70.694,
        provincia: 'Santiago',
        municipio: 'Santiago de los Caballeros',
        sector: 'Centro',
      );
      final d = u(
        lat: 19.485,
        lon: -70.604,
        provincia: 'Santiago',
        municipio: 'Tamboril',
        sector: 'Centro',
      );
      final r = TarifaTrayectoClasificador.clasificar(
        origen: o,
        destino: d,
        distanciaRutaKm: 28,
        umbralInterurbanoKm: umbral,
      );
      expect(r.tipoTrayecto, TarifaTrayectoTipo.interMunicipal);
      expect(r.interurbanoLargo, isFalse);
    });

    test('4 provincias distintas', () {
      final o = u(
        lat: 18.486,
        lon: -69.905,
        provincia: 'Distrito Nacional',
        municipio: 'Distrito Nacional',
      );
      final d = u(
        lat: 19.452,
        lon: -70.697,
        provincia: 'Santiago',
        municipio: 'Santiago de los Caballeros',
      );
      final r = TarifaTrayectoClasificador.clasificar(
        origen: o,
        destino: d,
        distanciaRutaKm: 155,
        umbralInterurbanoKm: umbral,
      );
      expect(r.tipoTrayecto, TarifaTrayectoTipo.interProvincial);
      expect(r.interurbanoLargo, isTrue);
    });

    test('5 mas de 50 km misma provincia', () {
      final o = u(
        lat: 18.627,
        lon: -68.708,
        provincia: 'La Altagracia',
        municipio: 'Higuey',
      );
      final d = u(
        lat: 18.681,
        lon: -68.405,
        provincia: 'La Altagracia',
        municipio: 'Higuey',
        sector: 'Bavaro',
      );
      final r = TarifaTrayectoClasificador.clasificar(
        origen: o,
        destino: d,
        distanciaRutaKm: 62,
        umbralInterurbanoKm: umbral,
      );
      expect(r.tipoTrayecto, TarifaTrayectoTipo.intraCiudad);
      expect(r.interurbanoLargo, isTrue);
    });

    test('6 menos de 50 km entre provincias', () {
      final o = u(
        lat: 19.55,
        lon: -71.75,
        provincia: 'Dajabon',
        municipio: 'Dajabon',
      );
      final d = u(
        lat: 19.42,
        lon: -71.48,
        provincia: 'Santiago Rodriguez',
        municipio: 'San Ignacio de Sabaneta',
      );
      final r = TarifaTrayectoClasificador.clasificar(
        origen: o,
        destino: d,
        distanciaRutaKm: 42,
        umbralInterurbanoKm: umbral,
      );
      expect(r.tipoTrayecto, TarifaTrayectoTipo.interProvincial);
      expect(r.interurbanoLargo, isFalse);
    });
  });

  group('casos limite', () {
    test('7 coordenadas nulas en ubicacion', () {
      final r = TarifaTrayectoClasificador.clasificar(
        origen: const TarifaTrayectoGeoUbicacion(
          provincia: 'Santiago',
          municipio: 'Santiago',
        ),
        destino: u(
          lat: 19.45,
          lon: -70.7,
          provincia: 'Santiago',
          municipio: 'Santiago',
        ),
        distanciaRutaKm: 10,
        umbralInterurbanoKm: umbral,
      );
      expect(r.tipoTrayecto, TarifaTrayectoTipo.indeterminado);
    });

    test('8 coordenadas invalidas', () {
      final r = TarifaTrayectoClasificador.clasificar(
        origen: const TarifaTrayectoGeoUbicacion(
          lat: double.nan,
          lon: 0,
          provincia: 'X',
          municipio: 'Y',
        ),
        destino: u(lat: 18.48, lon: -69.9, provincia: 'X', municipio: 'Y'),
        distanciaRutaKm: 5,
        umbralInterurbanoKm: umbral,
      );
      expect(r.tipoTrayecto, TarifaTrayectoTipo.indeterminado);
    });

    test('9 sin division administrativa', () {
      final r = TarifaTrayectoClasificador.clasificar(
        origen: u(lat: 18.48, lon: -69.9),
        destino: u(lat: 18.49, lon: -69.91),
        distanciaRutaKm: 2,
        umbralInterurbanoKm: umbral,
      );
      expect(r.tipoTrayecto, TarifaTrayectoTipo.indeterminado);
      expect(r.confianza, TarifaTrayectoConfianza.ninguna);
    });

    test('10 geocodificacion ambigua solo provincia', () {
      final r = TarifaTrayectoClasificador.clasificar(
        origen: u(
          lat: 18.48,
          lon: -69.9,
          provincia: 'Santo Domingo',
        ),
        destino: u(
          lat: 18.49,
          lon: -69.91,
          provincia: 'Santo Domingo',
        ),
        distanciaRutaKm: 4,
        umbralInterurbanoKm: umbral,
      );
      expect(r.tipoTrayecto, TarifaTrayectoTipo.indeterminado);
      expect(r.confianza, isNot(TarifaTrayectoConfianza.alta));
    });

    test('11 origen administrativo destino solo coords', () {
      final r = TarifaTrayectoClasificador.clasificar(
        origen: u(
          lat: 18.48,
          lon: -69.9,
          provincia: 'Distrito Nacional',
          municipio: 'Distrito Nacional',
        ),
        destino: u(lat: 18.49, lon: -69.91),
        distanciaRutaKm: 4,
        umbralInterurbanoKm: umbral,
      );
      expect(r.tipoTrayecto, TarifaTrayectoTipo.indeterminado);
    });

    test('12 destino administrativo origen solo coords', () {
      final r = TarifaTrayectoClasificador.clasificar(
        origen: u(lat: 18.48, lon: -69.9),
        destino: u(
          lat: 18.49,
          lon: -69.91,
          provincia: 'Distrito Nacional',
          municipio: 'Distrito Nacional',
        ),
        distanciaRutaKm: 4,
        umbralInterurbanoKm: umbral,
      );
      expect(r.tipoTrayecto, TarifaTrayectoTipo.indeterminado);
    });

    test('13 datos contradictorios sin provincia en un extremo', () {
      final r = TarifaTrayectoClasificador.clasificar(
        origen: u(
          lat: 18.48,
          lon: -69.9,
          municipio: 'Distrito Nacional',
        ),
        destino: u(
          lat: 18.49,
          lon: -69.91,
          provincia: 'Distrito Nacional',
          municipio: 'Distrito Nacional',
        ),
        distanciaRutaKm: 3,
        umbralInterurbanoKm: umbral,
      );
      expect(r.tipoTrayecto, TarifaTrayectoTipo.indeterminado);
      expect(r.motivo.toLowerCase(), contains('provincia'));
    });

    test('14 ruta real mayor que linea recta', () {
      final o = u(
        lat: 18.486,
        lon: -69.905,
        provincia: 'Distrito Nacional',
        municipio: 'Distrito Nacional',
      );
      final d = u(
        lat: 18.4297,
        lon: -69.6689,
        provincia: 'Santo Domingo',
        municipio: 'Boca Chica',
      );
      final r = TarifaTrayectoClasificador.clasificar(
        origen: o,
        destino: d,
        distanciaRutaKm: 35,
        umbralInterurbanoKm: umbral,
      );
      expect(r.distanciaLineaRectaKm, isNotNull);
      expect(r.distanciaRutaKm, greaterThan(r.distanciaLineaRectaKm!));
    });
  });

  group('parser google address_components', () {
    test('extrae provincia municipio sector RD', () {
      final ubicacion = TarifaTrayectoGeoParser.desdeAddressComponents(
        lat: 18.468,
        lon: -69.931,
        components: <Map<String, dynamic>>[
          <String, dynamic>{
            'long_name': 'Piantini',
            'types': <String>['neighborhood', 'political'],
          },
          <String, dynamic>{
            'long_name': 'Santo Domingo',
            'types': <String>['locality', 'political'],
          },
          <String, dynamic>{
            'long_name': 'Distrito Nacional',
            'types': <String>['administrative_area_level_1', 'political'],
          },
        ],
      );
      expect(ubicacion.provincia, 'Distrito Nacional');
      expect(ubicacion.municipio, 'Santo Domingo');
      expect(ubicacion.sector, 'Piantini');
      expect(ubicacion.fuente, TarifaTrayectoGeoFuente.googleAddressComponents);
    });
  });

  group('nacional RD', () {
    test('metro administrativo sigue interprovincial', () {
      final o = u(
        lat: 18.486,
        lon: -69.905,
        provincia: 'Distrito Nacional',
        municipio: 'Distrito Nacional',
      );
      final d = u(
        lat: 18.457,
        lon: -69.614,
        provincia: 'Provincia Santo Domingo',
        municipio: 'Santo Domingo Este',
      );
      final r = TarifaTrayectoClasificador.clasificar(
        origen: o,
        destino: d,
        distanciaRutaKm: 22,
        umbralInterurbanoKm: umbral,
      );
      expect(r.tipoTrayecto, TarifaTrayectoTipo.interProvincial);
      expect(
        GeoAdminRdNormalizador.canonicalCodigoProvincia(o.provincia),
        'distrito_nacional',
      );
    });
  });

  group('zona premium diagnostico', () {
    test('SDQ detectada sin afectar tipo', () {
      final o = u(
        lat: 18.55,
        lon: -69.95,
        provincia: 'Santo Domingo',
        municipio: 'Santo Domingo Este',
      );
      final d = u(
        lat: 18.4297,
        lon: -69.6689,
        provincia: 'Santo Domingo',
        municipio: 'Boca Chica',
      );
      expect(
        TarifaTrayectoClasificador.zonaPremiumIdEnTrayecto(
          origen: o,
          destino: d,
        ),
        'sdq',
      );
    });
  });
}