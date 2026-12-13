// Guardas de contrato — si fallan, alguien rompió el "cerebro" multiparada.
import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/modelo/viaje.dart';
import 'package:flygo_nuevo/utils/multiparada_ruta_helper.dart';
import 'package:flygo_nuevo/utils/viaje_navegacion_resolver.dart';

void main() {
  group('Contrato multiparada — invariantes', () {
    test('ViajeNavegacionResolver.legs == helper para mismo doc', () {
      const doc = <String, dynamic>{
        'categoria': 'multi',
        'multiparadaLegsTotal': 2,
        'latCliente': 18.47,
        'lonCliente': -69.92,
        'latDestino': 18.49,
        'lonDestino': -69.94,
        'destino': 'Final',
        'waypoints': <Map<String, dynamic>>[
          <String, dynamic>{
            'lat': 18.48,
            'lon': -69.93,
            'label': 'P1',
            'orden': 1,
          },
        ],
      };
      final helperLegs = MultiparadaRutaHelper.legsNavegacionMultiparada(
        viajeData: doc,
        waypointsModel: MultiparadaRutaHelper.waypointsDesdeDoc(doc),
        latDestinoModelo: 18.49,
        lonDestinoModelo: -69.94,
        labelDestino: 'Final',
      );
      final resolverLegs = ViajeNavegacionResolver.legsDesdeMap(doc);
      expect(resolverLegs.length, helperLegs.length);
      expect(resolverLegs.last.esFinal, isTrue);
      for (var i = 0; i < helperLegs.length; i++) {
        expect(resolverLegs[i].lat, closeTo(helperLegs[i].lat, 0.0001));
        expect(resolverLegs[i].lon, closeTo(helperLegs[i].lon, 0.0001));
        expect(resolverLegs[i].esFinal, helperLegs[i].esFinal);
      }
    });

    test('totalLegsUi nunca exige más legs que los resueltos localmente', () {
      final Viaje v = Viaje.fromMap(
        'inv',
        <String, dynamic>{
          'multiparadaLegsTotal': 99,
          'latCliente': 18.47,
          'lonCliente': -69.92,
          'latDestino': 18.49,
          'lonDestino': -69.94,
          'waypoints': <Map<String, dynamic>>[
            <String, dynamic>{
              'lat': 18.48,
              'lon': -69.93,
              'label': 'Única parada',
              'orden': 1,
            },
          ],
          'estado': 'en_curso',
          'aceptado': true,
        },
      );
      final int ui = ViajeNavegacionResolver.totalLegsUi(v);
      final int local = ViajeNavegacionResolver.legs(v).length;
      expect(local, 2);
      expect(ui, local);
      expect(ui, isNot(99));
    });

    test('origen(resolver) coincide con helper cuando latCliente válido', () {
      final Viaje v = Viaje.fromMap(
        'o1',
        <String, dynamic>{
          'latCliente': 18.471,
          'lonCliente': -69.921,
          'origen': 'Casa',
          'latDestino': 18.49,
          'lonDestino': -69.94,
          'estado': 'en_curso',
        },
      );
      final o = ViajeNavegacionResolver.origen(v);
      expect(o, isNotNull);
      expect(o!.lat, closeTo(18.471, 0.001));
    });

    test('origenParaRutaRestante prioriza GPS, luego última parada visitada', () {
      final Viaje v = Viaje.fromMap(
        'r1',
        <String, dynamic>{
          'categoria': 'multi',
          'latCliente': 18.47,
          'lonCliente': -69.92,
          'latDestino': 18.50,
          'lonDestino': -69.95,
          'waypoints': <Map<String, dynamic>>[
            <String, dynamic>{
              'lat': 18.48,
              'lon': -69.93,
              'label': 'P1',
              'orden': 1,
            },
            <String, dynamic>{
              'lat': 18.49,
              'lon': -69.94,
              'label': 'P2',
              'orden': 2,
            },
          ],
          'multiparadaParadasVisitadas': <Map<String, dynamic>>[
            <String, dynamic>{'legIndex': 0},
          ],
        },
      );
      final gps = ViajeNavegacionResolver.origenParaRutaRestante(
        v: v,
        legsVisitados: <int>{0},
        taxistaLat: 18.485,
        taxistaLon: -69.935,
      );
      expect(gps!.lat, closeTo(18.485, 0.0001));

      final sinGps = ViajeNavegacionResolver.origenParaRutaRestante(
        v: v,
        legsVisitados: <int>{0},
      );
      expect(sinGps!.lat, closeTo(18.48, 0.0001));
    });
  });
}