import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/modelo/zonas_premium_rd.dart';

void main() {
  group('aeropuertos nacionales por coordenadas', () {
    test('PUJ pin aeropuerto', () {
      expect(
        ZonasPremiumRd.zonaEnPunto(lat: 18.5674, lon: -68.3634)?.id,
        'puj',
      );
    });

    test('STI pin aeropuerto', () {
      expect(
        ZonasPremiumRd.zonaEnPunto(lat: 19.4061, lon: -70.6047)?.id,
        'sti',
      );
    });

    test('subtipo AEROPUERTO genérico no fuerza SDQ', () {
      expect(
        ZonasPremiumRd.zonaDesdeSubtipoTurismo('AEROPUERTO'),
        isNull,
      );
      expect(
        ZonasPremiumRd.zonaEnTrayecto(
          subtipoTurismo: 'AEROPUERTO',
          latDestino: 18.5674,
          lonDestino: -68.3634,
        )?.id,
        'puj',
      );
    });

    test('texto turismo PUJ', () {
      expect(
        ZonasPremiumRd.zonaDesdeSubtipoTurismo('AEROPUERTO PUJ PUNTA CANA')?.id,
        'puj',
      );
    });
  });
}